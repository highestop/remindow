import AppKit
import QuartzCore
import SwiftUI

@main
@MainActor
enum RemindowApp {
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
    private var hostingController: NSHostingController<FocusPanel>?
    private var preferredHeight: Double?
    private var persistPreferences = true
    private lazy var store = ReminderStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        PreviewData.configure()
        if CommandLine.arguments.contains("--read-check"), !PreviewData.enabled {
            ReadCheck.run()
            return
        }
        persistPreferences = !PreviewData.enabled
        #endif
        if persistPreferences, UserDefaults.standard.object(forKey: PanelSize.heightDefaultsKey) != nil {
            preferredHeight = UserDefaults.standard.double(forKey: PanelSize.heightDefaultsKey)
        }
        guard let button = status.button else { return }
        let label = String(localized: "Remindow")
        button.image = Self.statusImage()
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.target = self
        button.action = #selector(toggle)

        let size = currentSize(preferredHeight: preferredHeight)
        popover.contentSize = size
        let panel = FocusPanel(
            store: store,
            persistPreferences: persistPreferences,
            currentWidth: { [weak self] in
                let width = self?.popover.contentSize.width ?? 0
                return width > 0 ? width : CGFloat(PanelSize.defaultWidth)
            },
            currentHeight: { [weak self] in
                self?.popover.contentSize.height ?? CGFloat(PanelSize.defaultHeight)
            },
            onHeightDragStateChange: { [weak self] dragging in
                self?.setHeightDragging(dragging)
            },
            onResizeHeight: { [weak self] proposedHeight, finished in
                self?.resizeHeight(to: proposedHeight, finished: finished)
            }
        )
        let controller = NSHostingController(rootView: panel)
        // Supply the final size before AppKit chooses an anchor, including the first opening.
        controller.sizingOptions = []
        controller.preferredContentSize = size
        controller.view.frame.size = size
        // Anchor existing pixels to the top-left during live vertical resizing so the header stays steady.
        controller.view.layerContentsPlacement = .topLeft
        controller.view.layerContentsRedrawPolicy = .duringViewResize
        hostingController = controller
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
        app.submenu?.addItem(withTitle: String(localized: "Quit Remindow"),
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
        applySize(currentSize(preferredHeight: preferredHeight))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        DispatchQueue.main.async {
            guard self.popover.isShown else { return }
            NSApp.activate()
            self.popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
        }
    }

    private func availableBounds() -> NSSize? {
        (status.button?.window?.screen ?? NSScreen.main)?.visibleFrame.insetBy(dx: 24, dy: 24).size
    }

    private func currentSize(preferredHeight: Double?) -> NSSize {
        let available = availableBounds()
        return NSSize(
            width: PanelSize.clampedWidth(available: available.map { Double($0.width) }),
            height: PanelSize.clampedHeight(preferred: preferredHeight, available: available.map { Double($0.height) })
        )
    }

    private func applySize(_ size: NSSize) {
        hostingController?.preferredContentSize = size
        popover.contentSize = size
    }

    private func setHeightDragging(_ dragging: Bool) {
        if dragging {
            popover.animates = false
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.popover.animates = true
            }
        }
    }

    private func resizeHeight(to proposedHeight: CGFloat, finished: Bool) {
        let available = availableBounds()
        let width = PanelSize.clampedWidth(available: available.map { Double($0.width) })
        let height = PanelSize.clampedHeight(preferred: Double(proposedHeight),
                                             available: available.map { Double($0.height) })
        let targetSize = NSSize(width: width, height: height)

        if abs(targetSize.height - popover.contentSize.height) >= 0.5 ||
            abs(targetSize.width - popover.contentSize.width) >= 0.5 {
            // Update via preferredContentSize in one non-animated transaction and flush layout/display
            // synchronously so the popover window frame and top-anchored SwiftUI content move atomically.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            NSAnimationContext.beginGrouping()
            NSAnimationContext.current.duration = 0
            NSAnimationContext.current.allowsImplicitAnimation = false

            if popover.isShown, let controller = hostingController {
                controller.preferredContentSize = targetSize
                controller.view.window?.layoutIfNeeded()
                controller.view.layoutSubtreeIfNeeded()
                controller.view.window?.displayIfNeeded()
            } else {
                applySize(targetSize)
            }

            NSAnimationContext.endGrouping()
            CATransaction.commit()
        }

        if finished {
            preferredHeight = height
            if persistPreferences {
                UserDefaults.standard.set(height, forKey: PanelSize.heightDefaultsKey)
            }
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
