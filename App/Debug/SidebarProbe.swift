#if DEBUG
import AppKit
import QuartzCore

/// `--sidebar-probe <report>`: hides and shows the sidebar with the system toggle action and records
/// the sidebar width on every display frame, so the smoothness of the animation can be measured.
/// Then it moves the divider to 200, 1000, and 240 points, three seconds apart, and records the width
/// the sidebar took each time. The report lists frame intervals, animated widths, and resulting widths,
/// then the app quits. Starts 3 s after launch: hide at 3.5 s, show at 4.5 s, widths at 6, 9, and 12 s, report at 16 s.
/// Writes `<report>.begin` when it starts so a script can align screenshots and sampling.
final class SidebarProbe: NSObject {
    private static var current: SidebarProbe?

    private let output: URL
    private var phase = "idle"
    private var samples: [(phase: String, time: CFTimeInterval, width: Double)] = []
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { probe.begin() }
    }

    private func begin() {
        guard let window = NSApp.windows.first(where: { $0.isVisible && Self.splitView(in: $0.contentView) != nil }),
              let contentView = window.contentView,
              let split = Self.splitView(in: contentView),
              let controller = split.delegate as? NSSplitViewController
        else {
            finish(["status": "failed", "reason": "no split view"])
            return
        }
        self.split = split
        FileManager.default.createFile(atPath: output.path + ".begin", contents: nil)
        let link = contentView.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        let steps: [(Double, String)] = [(0.5, "hide"), (1.5, "show"), (2.5, "measured")]
        for (delay, name) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
                phase = name
                if name == "measured" {
                    link.invalidate()
                } else {
                    controller.toggleSidebar(nil)
                }
            }
        }
        for (index, requested) in [200.0, 1000.0, 240.0].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3 + Double(index) * 3) { [self] in
                split.setPosition(requested, ofDividerAt: 0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                    guard let sidebar = split.arrangedSubviews.first else { return }
                    let width = split.isSubviewCollapsed(sidebar) ? 0 : Double(sidebar.frame.width)
                    resultingWidths.append(["requested": requested, "width": width])
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 13) { [self] in report() }
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let sidebar = split?.arrangedSubviews.first else { return }
        let width = split?.isSubviewCollapsed(sidebar) == true ? 0 : sidebar.frame.width
        samples.append((phase, link.timestamp, Double(width)))
    }

    private func report() {
        var phases: [String: Any] = [:]
        for name in ["idle", "hide", "show"] {
            let frames = samples.filter { $0.phase == name }
            let intervals = zip(frames.dropFirst(), frames).map { ($0.time - $1.time) * 1000 }
            let nominal = intervals.sorted().dropFirst(intervals.count / 2).first ?? 0
            let dropped = intervals.reduce(0) { total, interval in
                nominal > 0 && interval > nominal * 1.5 ? total + Int((interval / nominal).rounded()) - 1 : total
            }
            var widths: [Int] = []
            for frame in frames where widths.last != Int(frame.width.rounded()) {
                widths.append(Int(frame.width.rounded()))
            }
            let slow = zip(intervals.indices, intervals).filter { nominal > 0 && $0.1 > nominal * 1.5 }.map { index, interval in
                "frame \(index + 1) \(Int(interval)) ms at width \(Int(frames[index].width))"
            }
            phases[name] = [
                "slowFrames": slow,
                "frames": frames.count,
                "nominalIntervalMs": (nominal * 100).rounded() / 100,
                "maxIntervalMs": ((intervals.max() ?? 0) * 100).rounded() / 100,
                "droppedFrames": dropped,
                "widths": widths,
            ]
        }
        finish(["status": "measured", "phases": phases, "widths": resultingWidths])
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
