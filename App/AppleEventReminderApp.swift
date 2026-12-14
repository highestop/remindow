import AppKit
import SwiftUI

@main
struct AppleEventReminderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = ReminderStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .environmentObject(store)
                .frame(minWidth: 680, minHeight: 420)
        }
        .defaultSize(width: 920, height: 640)
        .commands {
            SidebarCommands()
            ReminderCommands()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        DebugTasks.runIfRequested()
        SidebarProbe.startIfRequested()
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// Menu commands that act on the focused window.
struct ReminderCommands: Commands {
    @FocusedObject private var model: WindowModel?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Reminder") { model?.requestNewReminder() }
                .keyboardShortcut("n")
                .disabled(!(model?.canCreateReminder ?? false))
            Button("New List") { model?.listEditor = .new }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model?.store.access != .granted)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Show Info") { model?.showInfoForSelection() }
                .keyboardShortcut("i")
                .disabled(model?.selectedReminderIDs.count != 1)
            Button((model?.selectionIsAllCompleted ?? false) ? "Mark as Incomplete" : "Mark as Completed") {
                model?.toggleCompletionOfSelection()
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(model?.selectedReminderIDs.isEmpty ?? true)
        }

        CommandGroup(replacing: .textEditing) {
            Button("Find") { model?.requestSearchFocus() }
                .keyboardShortcut("f")
                .disabled(model == nil)
        }

        CommandGroup(after: .sidebar) {
            Button((model?.isShowingCompletedInList ?? false) ? "Hide Completed" : "Show Completed") {
                model?.toggleShowCompleted()
            }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(model?.selectedListID == nil)
            Divider()
        }
    }
}
