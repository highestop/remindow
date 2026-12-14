import AppKit
import SwiftUI

/// The sidebar has three widths: hidden, compact (icon and count), and wide (icon, name, and count).
/// Hidden is the split view's collapsed state. Dragging the divider moves between the other two in steps.
enum SidebarWidth: String {
    case compact
    case wide

    static let cardHeight: CGFloat = 40
    static let horizontalInset: CGFloat = 14

    var cardWidth: CGFloat {
        switch self {
        case .compact: return 68
        case .wide: return 204
        }
    }

    var columnWidth: CGFloat { cardWidth + Self.horizontalInset * 2 }

    /// The step nearest to a dragged width.
    static func nearest(to width: CGFloat) -> SidebarWidth {
        width < (compact.columnWidth + wide.columnWidth) / 2 ? .compact : .wide
    }
}

/// Snaps the sidebar divider to the compact or wide width while the user drags it,
/// so the sidebar never rests at any other width.
struct SidebarWidthSnapper: NSViewRepresentable {
    @Binding var width: SidebarWidth

    func makeNSView(context: Context) -> SnapperView {
        SnapperView()
    }

    func updateNSView(_ view: SnapperView, context: Context) {
        view.preferred = width
        view.onChange = { newValue in
            if width != newValue { width = newValue }
        }
    }

    final class SnapperView: NSView {
        var preferred: SidebarWidth = .wide
        var onChange: ((SidebarWidth) -> Void)?

        private weak var splitView: NSSplitView?
        private var observers: [NSObjectProtocol] = []
        private var mouseUpMonitor: Any?
        private var isAdjusting = false
        private var attachAttempts = 0
        private var pendingSettle: DispatchWorkItem?

        deinit {
            observers.forEach(NotificationCenter.default.removeObserver)
            if let mouseUpMonitor { NSEvent.removeMonitor(mouseUpMonitor) }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach()
        }

        /// Finds the enclosing split view. SwiftUI may finish building the hierarchy a moment later.
        private func attach() {
            guard window != nil, splitView == nil else { return }
            var ancestor = superview
            while let view = ancestor, !(view is NSSplitView) {
                ancestor = view.superview
            }
            guard let split = ancestor as? NSSplitView else {
                attachAttempts += 1
                if attachAttempts < 20 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.attach() }
                }
                return
            }
            splitView = split
            observers.append(NotificationCenter.default.addObserver(
                forName: NSSplitView.didResizeSubviewsNotification, object: split, queue: .main
            ) { [weak self] _ in
                self?.snapWhileDragging()
            })
            mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
                DispatchQueue.main.async { self?.snap() }
                return event
            }
            DispatchQueue.main.async { [weak self] in self?.restorePreferred() }
        }

        private var sidebar: NSView? {
            guard let split = splitView, let first = split.arrangedSubviews.first,
                  !split.isSubviewCollapsed(first), !first.isHidden
            else { return nil }
            return first
        }

        private func restorePreferred() {
            applyLimits()
            guard !isAdjusting, let split = splitView, let sidebar,
                  sidebar.frame.width >= SidebarWidth.compact.columnWidth - 0.5
            else { return }
            if abs(sidebar.frame.width - preferred.columnWidth) > 0.5 {
                setPosition(preferred.columnWidth, in: split)
            }
        }

        /// Steps while the mouse is down. Other resizes, such as the expand animation after
        /// Show Sidebar, settle on the remembered step once they finish.
        private func snapWhileDragging() {
            if NSEvent.pressedMouseButtons & 1 == 1 {
                snap()
                return
            }
            pendingSettle?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.restorePreferred() }
            pendingSettle = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }

        private func snap() {
            guard !isAdjusting, let split = splitView, let sidebar else { return }
            applyLimits()
            let width = sidebar.frame.width
            // Narrower than compact means the split view is collapsing or expanding the sidebar.
            guard width >= SidebarWidth.compact.columnWidth - 0.5 else { return }
            let target = SidebarWidth.nearest(to: width)
            if abs(width - target.columnWidth) > 0.5 {
                setPosition(target.columnWidth, in: split)
            }
            if target != preferred {
                preferred = target
                onChange?(target)
            }
        }

        private func setPosition(_ position: CGFloat, in split: NSSplitView) {
            isAdjusting = true
            split.setPosition(position, ofDividerAt: 0)
            isAdjusting = false
        }

        /// The system gives the sidebar a 140 pt minimum, wider than the compact column.
        /// Setting the limits on the split view item lets the divider reach both steps.
        private func applyLimits() {
            guard let controller = splitView?.delegate as? NSSplitViewController,
                  let item = controller.splitViewItems.first else { return }
            if item.minimumThickness != SidebarWidth.compact.columnWidth {
                item.minimumThickness = SidebarWidth.compact.columnWidth
            }
            if item.maximumThickness != SidebarWidth.wide.columnWidth {
                item.maximumThickness = SidebarWidth.wide.columnWidth
            }
        }
    }
}
