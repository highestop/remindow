import AppKit

@main
enum AppleEventReminderApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let store = ReminderStore()
    private var windowControllers: [MainWindowController] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        #if DEBUG
        DebugTasks.runIfRequested()
        #endif

        // Headless Debug tasks exit inside `runIfRequested`; avoid flashing a window for them.
        #if DEBUG
        let headlessFlags = ["--integration-check", "--design-fixture", "--remove-design-fixture", "--survey"]
        if CommandLine.arguments.contains(where: headlessFlags.contains) {
            return
        }
        #endif

        openMainWindow(activate: !CommandLine.arguments.contains("--background"))

        #if DEBUG
        if CommandLine.arguments.contains("--open-list-editor"), let first = windowControllers.first {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                first.model.listEditor = .new
            }
        }
        SidebarProbe.startIfRequested()
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openMainWindow(activate: true)
        }
        return true
    }

    private func openMainWindow(activate: Bool) {
        let controller = MainWindowController(store: store)
        windowControllers.append(controller)
        if activate {
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            controller.window?.orderBack(nil)
        }
    }

    private var activeController: MainWindowController? {
        if let key = NSApp.keyWindow?.windowController as? MainWindowController { return key }
        if let main = NSApp.mainWindow?.windowController as? MainWindowController { return main }
        return windowControllers.first { $0.window?.isVisible == true } ?? windowControllers.first
    }

    // MARK: Main Menu

    private func buildMainMenu() {
        let mainMenu = NSMenu()
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Apple Event Reminder"

        // Application menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: appName)
        appMenu.addItem(withTitle: String(localized: "About \(appName)"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Hide \(appName)"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: String(localized: "Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: String(localized: "Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "Quit \(appName)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: String(localized: "File"))
        let newReminder = fileMenu.addItem(withTitle: String(localized: "New Reminder"), action: #selector(menuNewReminder(_:)), keyEquivalent: "n")
        newReminder.target = self
        let newList = fileMenu.addItem(withTitle: String(localized: "New List"), action: #selector(menuNewList(_:)), keyEquivalent: "N")
        newList.keyEquivalentModifierMask = [.command, .shift]
        newList.target = self
        fileMenu.addItem(.separator())
        let newWindow = fileMenu.addItem(withTitle: String(localized: "New Window"), action: #selector(menuNewWindow(_:)), keyEquivalent: "")
        newWindow.target = self
        fileMenu.addItem(withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: String(localized: "Edit"))
        editMenu.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let showInfo = editMenu.addItem(withTitle: String(localized: "Show Info"), action: #selector(menuShowInfo(_:)), keyEquivalent: "i")
        showInfo.target = self
        let toggleComplete = editMenu.addItem(withTitle: String(localized: "Mark as Completed"), action: #selector(menuToggleCompleted(_:)), keyEquivalent: "C")
        toggleComplete.keyEquivalentModifierMask = [.command, .shift]
        toggleComplete.target = self
        editMenu.addItem(.separator())
        let find = editMenu.addItem(withTitle: String(localized: "Find"), action: #selector(menuFind(_:)), keyEquivalent: "f")
        find.target = self
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: String(localized: "View"))
        let showCompleted = viewMenu.addItem(withTitle: String(localized: "Show Completed"), action: #selector(menuToggleShowCompleted(_:)), keyEquivalent: "H")
        showCompleted.keyEquivalentModifierMask = [.command, .shift]
        showCompleted.target = self
        viewMenu.addItem(.separator())
        let toggleSidebar = viewMenu.addItem(withTitle: String(localized: "Toggle Sidebar"), action: #selector(menuToggleSidebar(_:)), keyEquivalent: "s")
        toggleSidebar.keyEquivalentModifierMask = [.command, .option]
        toggleSidebar.target = self
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: String(localized: "Window"))
        windowMenu.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: String(localized: "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: String(localized: "Bring All to Front"), action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    // MARK: Menu Actions

    @objc private func menuNewReminder(_ sender: Any?) {
        activeController?.model.requestNewReminder()
    }

    @objc private func menuNewList(_ sender: Any?) {
        activeController?.addListAction(sender)
    }

    @objc private func menuNewWindow(_ sender: Any?) {
        openMainWindow(activate: true)
    }

    @objc private func menuShowInfo(_ sender: Any?) {
        activeController?.model.showInfoForSelection()
    }

    @objc private func menuToggleCompleted(_ sender: Any?) {
        activeController?.model.toggleCompletionOfSelection()
    }

    @objc private func menuFind(_ sender: Any?) {
        activeController?.focusSearch()
    }

    @objc private func menuToggleShowCompleted(_ sender: Any?) {
        activeController?.model.toggleShowCompleted()
    }

    @objc private func menuToggleSidebar(_ sender: Any?) {
        activeController?.toggleSidebarAction(sender)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        let model = activeController?.model
        switch menuItem.action {
        case #selector(menuNewReminder(_:)):
            return model?.canCreateReminder ?? false
        case #selector(menuNewList(_:)):
            return store.access == .granted
        case #selector(menuShowInfo(_:)):
            return model?.selectedReminderIDs.count == 1
        case #selector(menuToggleCompleted(_:)):
            let allDone = model?.selectionIsAllCompleted ?? false
            menuItem.title = allDone ? String(localized: "Mark as Incomplete") : String(localized: "Mark as Completed")
            return !(model?.selectedReminderIDs.isEmpty ?? true)
        case #selector(menuFind(_:)):
            return activeController != nil
        case #selector(menuToggleShowCompleted(_:)):
            let showing = model?.isShowingCompletedInList ?? false
            menuItem.title = showing ? String(localized: "Hide Completed") : String(localized: "Show Completed")
            return model?.selectedListID != nil
        case #selector(menuToggleSidebar(_:)):
            return activeController != nil
        default:
            return true
        }
    }
}
