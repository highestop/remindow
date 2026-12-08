import AppKit
import Combine
import SwiftUI

@main
struct AppleEventReminderApp: App {
    @Environment(\.openWindow) private var openWindow
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = ReminderStore()

    var body: some Scene {
        Window("Apple Event Reminder", id: "main") {
            MainView()
                .environmentObject(store)
                .frame(minWidth: 700, minHeight: 540)
                .background(WindowReference { delegate.mainWindow = $0 })
                .task {
                    delegate.configure(store: store)
                    await store.refresh()
                    #if DEBUG
                    await IntegrationChecks.runIfRequested(store: store)
                    #endif
                }
        }
        .defaultSize(width: 1140, height: 760)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 Apple Event Reminder") { delegate.showAbout() }
            }
            CommandGroup(after: .sidebar) {
                ForEach(FocusLens.allCases) { lens in
                    Button(lens.title) { NotificationCenter.default.post(name: .reminderNavigation, object: ReminderDestination.focus(lens)) }
                        .keyboardShortcut(KeyEquivalent(lens.shortcut), modifiers: .command)
                }
                Button("所有事项") {
                    NotificationCenter.default.post(name: .reminderNavigation, object: ReminderDestination.collection(""))
                }
                .keyboardShortcut("5", modifiers: .command)
                Button("排期月历") {
                    NotificationCenter.default.post(name: .reminderNavigation, object: ReminderDestination.calendar)
                }
                .keyboardShortcut("6", modifiers: .command)
                Button("回到今天") { NotificationCenter.default.post(name: .reminderJumpToToday, object: nil) }
                    .keyboardShortcut("t", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) {
                Button("新建事项") { NotificationCenter.default.post(name: .reminderNew, object: nil) }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!store.permissionGranted)
            }
            CommandGroup(after: .newItem) {
                Button("显示关注清单") {
                    openWindow(id: "main")
                    delegate.showMainWindow()
                }
                    .keyboardShortcut("0", modifiers: .command)
                Button("快速查看关注") { delegate.togglePopover() }
                    .keyboardShortcut("0", modifiers: [.command, .shift])
                Button("重新载入") { Task { await store.refresh() } }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var mainWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var subscription: AnyCancellable?

    func configure(store: ReminderStore) {
        guard statusItem == nil else { return }
        NSApplication.shared.appearance = nil
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--light-appearance") {
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
        }
        #endif
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        item.button?.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "需要关注的事项")
        item.button?.image?.isTemplate = true
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 360, height: 420)
        popover.contentViewController = NSHostingController(rootView:
            FocusMenuView(openMain: { [weak self] in self?.showMainWindow() }).environmentObject(store))
        subscription = Publishers.CombineLatest(store.$items, store.$today).sink { [weak self] items, today in
            let count = items.filter { $0.status(on: today) == .focus }.count
            self?.statusItem?.button?.title = " \(count)"
            self?.statusItem?.button?.toolTip = "当前需要关注 \(count) 项"
            NSApplication.shared.dockTile.badgeLabel = count == 0 ? nil : String(count)
        }
    }

    @objc func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func showMainWindow() {
        popover.performClose(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        mainWindow?.makeKeyAndOrderFront(nil)
    }

    func showAbout() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            options[.applicationIcon] = icon
        }
        NSApplication.shared.orderFrontStandardAboutPanel(options: options)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

private struct WindowReference: NSViewRepresentable {
    let capture: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.titleVisibility = .hidden
                window.titlebarSeparatorStyle = .none
                capture(window)
            }
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
