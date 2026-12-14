#if DEBUG
import AppKit
import QuartzCore

/// `--sidebar-probe <report>`: hides and shows the sidebar with the system toggle action and records
/// continuous display-link frame intervals (including across the toggle boundary) and synchronous
/// `toggleSidebar` call duration, then moves the divider to 200, 1000, and 240 points and records
/// the resulting widths. Add `--probe-window-width <points>` to test a narrow window.
final class SidebarProbe: NSObject {
    private static var current: SidebarProbe?

    private let output: URL
    private var phase = "idle"
    private var samples: [(phase: String, time: CFTimeInterval, width: Double)] = []
    private var syncDurationsMs: [String: Double] = [:]
    private var toolbarChanges: [String] = []
    private var lastToolbar = ""
    private weak var window: NSWindow?
    private var link: CADisplayLink?
    private weak var split: NSSplitView?
    private var resultingWidths: [[String: Double]] = []

    private init(output: URL) {
        self.output = output
    }

    static func startIfRequested() {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--sidebar-probe"), arguments.indices.contains(index + 1) else { return }
        let probe = SidebarProbe(output: URL(fileURLWithPath: arguments[index + 1]))
        current = probe
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { probe.begin() }
    }

    private func begin() {
        guard let window = NSApp.windows.first(where: { Self.splitView(in: $0.contentView) != nil }),
              let contentView = window.contentView,
              let split = Self.splitView(in: contentView),
              let controller = split.delegate as? NSSplitViewController
        else {
            finish(["status": "failed", "reason": "no split view"])
            return
        }
        self.split = split
        self.window = window
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--probe-window-width"), arguments.indices.contains(index + 1),
           let width = Double(arguments[index + 1]) {
            var frame = window.frame
            frame.size.width = width
            window.setFrame(frame, display: true)
        }
        FileManager.default.createFile(atPath: output.path + ".begin", contents: nil)
        let link = contentView.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link

        var counts: [String: Int] = [:]
        for delay in [0.5, 1.5, 2.5, 3.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
                let collapsed = split.arrangedSubviews.first.map { split.isSubviewCollapsed($0) } ?? false
                let direction = collapsed ? "show" : "hide"
                counts[direction, default: 0] += 1
                let name = "\(direction)\(counts[direction]!)"
                phase = name
                let start = CACurrentMediaTime()
                controller.toggleSidebar(nil)
                let syncMs = ((CACurrentMediaTime() - start) * 1000 * 100).rounded() / 100
                syncDurationsMs[name] = syncMs
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [self] in
            phase = "measured"
            link.invalidate()
        }
        for (index, requested) in [200.0, 1000.0, 240.0].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0 + Double(index) * 1.5) { [self] in
                split.setPosition(requested, ofDividerAt: 0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
                    guard let sidebar = split.arrangedSubviews.first else { return }
                    let width = split.isSubviewCollapsed(sidebar) ? 0 : Double(sidebar.frame.width)
                    resultingWidths.append(["requested": requested, "width": width])
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.5) { [self] in report() }
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let sidebar = split?.arrangedSubviews.first else { return }
        let width = split?.isSubviewCollapsed(sidebar) == true ? 0 : sidebar.frame.width
        samples.append((phase, link.timestamp, Double(width)))
        let toolbar = window?.toolbar?.visibleItems?.map(\.itemIdentifier.rawValue).joined(separator: ", ") ?? ""
        if toolbar != lastToolbar {
            lastToolbar = toolbar
            toolbarChanges.append("\(phase) width \(Int(width)): \(toolbar)")
        }
    }

    private func report() {
        let allIntervals = zip(samples.dropFirst(), samples).map { ($0.time - $1.time) * 1000 }
        let nominal = allIntervals.sorted().dropFirst(allIntervals.count / 2).first ?? 0
        var continuousSlow: [String] = []
        var totalDropped = 0
        for i in 1..<samples.count {
            let dt = (samples[i].time - samples[i - 1].time) * 1000
            if nominal > 0 && dt > nominal * 1.5 {
                let drops = Int((dt / nominal).rounded()) - 1
                totalDropped += drops
                continuousSlow.append(
                    String(format: "frame %d [%@ -> %@] %.1f ms (width %d->%d)",
                           i, samples[i - 1].phase, samples[i].phase, dt,
                           Int(samples[i - 1].width), Int(samples[i].width))
                )
            }
        }

        var phases: [String: Any] = [:]
        for name in ["idle", "hide1", "show1", "hide2", "show2"] {
            let frames = samples.filter { $0.phase == name }
            var widths: [Int] = []
            for frame in frames where widths.last != Int(frame.width.rounded()) {
                widths.append(Int(frame.width.rounded()))
            }
            phases[name] = [
                "frames": frames.count,
                "syncDurationMs": syncDurationsMs[name] ?? 0,
                "widths": widths,
            ]
        }

        finish([
            "status": "measured",
            "totalFrames": samples.count,
            "nominalIntervalMs": (nominal * 100).rounded() / 100,
            "maxIntervalMs": ((allIntervals.max() ?? 0) * 100).rounded() / 100,
            "totalDroppedFrames": totalDropped,
            "slowFrames": continuousSlow,
            "phases": phases,
            "widths": resultingWidths,
            "toolbar": toolbarChanges,
        ])
    }

    private func finish(_ report: [String: Any]) {
        var report = report
        report["task"] = "--sidebar-probe"
        DebugTasks.write(report, to: output)
        exit(0)
    }

    private static func splitView(in view: NSView?) -> NSSplitView? {
        guard let view else { return nil }
        if let split = view as? NSSplitView, split.delegate is NSSplitViewController { return split }
        for child in view.subviews {
            if let found = splitView(in: child) { return found }
        }
        return nil
    }
}
#endif
