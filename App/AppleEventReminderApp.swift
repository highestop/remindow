import AppKit
import SwiftUI

@main
@MainActor
enum AppleEventReminderApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private lazy var store = ReminderStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        PreviewData.configure()
        if CommandLine.arguments.contains("--read-check"), !PreviewData.enabled {
            ReadCheck.run()
            return
        }
        #endif
        guard let button = status.button else { return }
        let label = String(localized: "Apple Event Reminder")
        button.image = Self.statusImage()
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.target = self
        button.action = #selector(toggle)

        let available = (button.window?.screen ?? NSScreen.main)?.visibleFrame.insetBy(dx: 24, dy: 24)
        let size = NSSize(width: min(600, available?.width ?? 600),
                          height: min(500, available?.height ?? 500))
        let panel = FocusPanel(store: store).frame(width: size.width, height: size.height)
        let controller = NSHostingController(rootView: panel)
        // Supply the final size before AppKit chooses an anchor, including the first opening.
        controller.sizingOptions = []
        controller.preferredContentSize = size
        controller.view.frame.size = size
        popover.contentViewController = controller
        popover.contentSize = size
        popover.behavior = .transient
        #if DEBUG
        popover.appearance = NSApp.appearance
        #endif

        let menu = NSMenu()
        let app = NSMenuItem()
        menu.addItem(app)
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: String(localized: "Quit Apple Event Reminder"),
                             action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return true
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func show() {
        guard let button = status.button, !popover.isShown else { return }
        store.checkEnvironment()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        DispatchQueue.main.async {
            guard self.popover.isShown else { return }
            NSApp.activate()
            self.popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if popover.isShown { popover.performClose(nil) }
    }

    // Draw the app icon's two boundaries and check as a monochrome, resolution-independent template.
    private static func statusImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.lineWidth = 2
            path.move(to: NSPoint(x: 2, y: 3))
            path.line(to: NSPoint(x: 2, y: 15))
            path.move(to: NSPoint(x: 5.5, y: 9))
            path.line(to: NSPoint(x: 9, y: 12.5))
            path.line(to: NSPoint(x: 16, y: 4))
            path.stroke()
            NSColor.black.withAlphaComponent(0.45).setStroke()
            let end = NSBezierPath()
            end.lineWidth = 2
            end.lineCapStyle = .round
            end.move(to: NSPoint(x: 16, y: 4))
            end.line(to: NSPoint(x: 16, y: 15))
            end.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
