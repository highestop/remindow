import AppKit
import Combine
import SwiftUI

/// Keep AppKit's sidebar toggle and animation, but give the divider no drag target.
private final class MainSplitViewController: NSSplitViewController {
    override func splitView(_ splitView: NSSplitView, effectiveRect proposed: NSRect,
                            forDrawnRect drawn: NSRect, ofDividerAt index: Int) -> NSRect {
        _ = super.splitView(splitView, effectiveRect: proposed, forDrawnRect: drawn, ofDividerAt: index)
        return .zero
    }

    override func splitView(_ splitView: NSSplitView, additionalEffectiveRectOfDividerAt index: Int) -> NSRect {
        _ = super.splitView(splitView, additionalEffectiveRectOfDividerAt: index)
        return .zero
    }
}

/// Pure AppKit window controller with native `NSSplitViewController` and `NSToolbar`,
/// matching system Reminders' structure and keeping sidebar hide/show animations locked at 60 fps.
final class MainWindowController: NSWindowController, NSToolbarDelegate, NSSearchFieldDelegate, NSWindowDelegate {
    private static let selectionStorageKey = "sidebarSelection"
    private static let toolbarIdentifier = NSToolbar.Identifier("MainWindowToolbar")
    private static let addListItemID = NSToolbarItem.Identifier("addList")
    private static let newReminderItemID = NSToolbarItem.Identifier("newReminder")
    private static let searchItemID = NSToolbarItem.Identifier("search")

    let store: ReminderStore
    let model: WindowModel
    private let splitViewController = MainSplitViewController()

    private let sidebarVC: SidebarViewController
    private let detailHostingVC: NSHostingController<DetailContainerView>
    private var addListItem: NSToolbarItem?
    private var newReminderItem: NSToolbarItem?
    private var searchItem: NSSearchToolbarItem?
    private var cancellables: Set<AnyCancellable> = []
    private var keyMonitor: Any?
    private var isSyncingSearch = false

    init(store: ReminderStore) {
        self.store = store
        let model = WindowModel(store: store)
        self.model = model
        self.sidebarVC = SidebarViewController(store: store, model: model)

        let detailRoot = DetailContainerView(store: store, model: model)
        self.detailHostingVC = NSHostingController(rootView: detailRoot)
        self.detailHostingVC.sizingOptions = []

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 680, height: 420)
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MainWindow")

        super.init(window: window)
        window.delegate = self

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarVC)
        sidebarItem.minimumThickness = SidebarViewController.width
        sidebarItem.maximumThickness = SidebarViewController.width
        sidebarItem.canCollapseFromWindowResize = false
        sidebarItem.isSpringLoaded = false
        sidebarItem.allowsFullHeightLayout = true

        let detailItem = NSSplitViewItem(viewController: detailHostingVC)
        detailItem.minimumThickness = 360
        detailItem.allowsFullHeightLayout = true

        splitViewController.addSplitViewItem(sidebarItem)
        splitViewController.addSplitViewItem(detailItem)
        window.contentViewController = splitViewController

        let toolbar = NSToolbar(identifier: Self.toolbarIdentifier)
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        model.window = window
        model.undoManager = window.undoManager
        if let saved = UserDefaults.standard.string(forKey: Self.selectionStorageKey),
           let restored = SidebarSelection(storageValue: saved) {
            model.selection = restored
        }
        if store.access == .notDetermined {
            store.requestAccess()
        }

        bind()
        installKeyMonitor()
        updateToolbarValidation()
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model.isWindowKey = true
    }

    func windowDidResignKey(_ notification: Notification) {
        model.isWindowKey = false
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window else { return event }
            guard window.attachedSheet == nil else { return event }
            // Never intercept keys while typing in any text field (title, notes, search, popover).
            if window.firstResponder is NSTextView {
                return event
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // ⌘A selects all visible reminders when not editing text.
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a",
               !self.model.visibleReminderIDs.isEmpty {
                self.model.selectAllVisible()
                return nil
            }

            // Up / Down arrows (with optional Shift to extend selection).
            if flags.subtracting([.shift, .numericPad, .function]).isEmpty {
                switch event.keyCode {
                case 126: // Up arrow
                    if !self.model.visibleReminderIDs.isEmpty {
                        self.model.moveSelection(delta: -1, extending: flags.contains(.shift))
                        return nil
                    }
                case 125: // Down arrow
                    if !self.model.visibleReminderIDs.isEmpty {
                        self.model.moveSelection(delta: 1, extending: flags.contains(.shift))
                        return nil
                    }
                case 36, 76: // Return / Enter starts inline editing of single selected reminder
                    if flags.isEmpty, self.model.selectedReminderIDs.count == 1 {
                        self.model.beginEditingSelection()
                        return nil
                    }
                case 51, 117: // Backspace / Forward Delete removes selected reminders
                    if flags.isEmpty, !self.model.selectedReminderIDs.isEmpty {
                        self.model.deleteSelection()
                        return nil
                    }
                case 53: // Escape closes info popover or clears selection
                    if flags.isEmpty {
                        if self.model.infoReminderID != nil {
                            self.model.infoReminderID = nil
                            return nil
                        }
                        if !self.model.selectedReminderIDs.isEmpty {
                            self.model.clearSelection()
                            return nil
                        }
                    }
                default:
                    break
                }
            }
            return event
        }
    }

    private func bind() {
        model.$selection
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] selection in
                guard let self else { return }
                UserDefaults.standard.set(selection.storageValue, forKey: Self.selectionStorageKey)
                self.model.clearSelection()
                self.model.infoReminderID = nil
                if !self.model.searchText.isEmpty {
                    self.model.searchText = ""
                }
                self.updateToolbarValidation()
            }
            .store(in: &cancellables)

        model.$searchText
            .receive(on: RunLoop.main)
            .sink { [weak self] text in
                guard let self else { return }
                if !self.isSyncingSearch, let field = self.searchItem?.searchField, field.stringValue != text {
                    field.stringValue = text
                }
                self.updateToolbarValidation()
            }
            .store(in: &cancellables)

        model.$searchFocusRequest
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.focusSearch()
            }
            .store(in: &cancellables)

        store.$access
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateToolbarValidation() }
            .store(in: &cancellables)

        store.$lists
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if let id = self.model.selectedListID, self.store.hasLoaded, self.store.list(id) == nil {
                    self.model.selection = .smart(.today)
                }
                self.updateToolbarValidation()
            }
            .store(in: &cancellables)
    }

    private func updateToolbarValidation() {
        addListItem?.isEnabled = store.access == .granted
        newReminderItem?.isEnabled = model.canCreateReminder
    }

    func focusSearch() {
        searchItem?.beginSearchInteraction()
        if let field = searchItem?.searchField {
            window?.makeFirstResponder(field)
        }
    }

    @objc func toggleSidebarAction(_ sender: Any?) {
        splitViewController.toggleSidebar(sender)
    }

    @objc func addListAction(_ sender: Any?) {
        guard store.access == .granted else { return }
        model.listEditor = .new
    }

    @objc func newReminderAction(_ sender: Any?) {
        model.requestNewReminder()
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .flexibleSpace,
            Self.addListItemID,
            .toggleSidebar,
            .sidebarTrackingSeparator,
            .flexibleSpace,
            Self.newReminderItemID,
            Self.searchItemID,
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case .toggleSidebar:
            let item = NSToolbarItem(itemIdentifier: .toggleSidebar)
            item.label = String(localized: "Toggle Sidebar")
            item.toolTip = String(localized: "Toggle Sidebar")
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: item.label)
            item.target = splitViewController
            item.action = #selector(NSSplitViewController.toggleSidebar(_:))
            item.isBordered = true
            return item

        case Self.addListItemID:
            let item = NSToolbarItem(itemIdentifier: Self.addListItemID)
            item.label = String(localized: "Add List")
            item.toolTip = String(localized: "Add List")
            item.image = NSImage(systemSymbolName: "list.bullet.rectangle.portrait", accessibilityDescription: item.label)
            item.target = self
            item.action = #selector(addListAction(_:))
            item.isBordered = true
            item.isEnabled = store.access == .granted
            addListItem = item
            return item

        case Self.newReminderItemID:
            let item = NSToolbarItem(itemIdentifier: Self.newReminderItemID)
            item.label = String(localized: "New Reminder")
            item.toolTip = String(localized: "New Reminder")
            item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: item.label)
            item.target = self
            item.action = #selector(newReminderAction(_:))
            item.isBordered = true
            item.isEnabled = model.canCreateReminder
            newReminderItem = item
            return item

        case Self.searchItemID:
            let item = NSSearchToolbarItem(itemIdentifier: Self.searchItemID)
            item.preferredWidthForSearchField = 200
            item.resignsFirstResponderWithCancel = true
            item.searchField.placeholderString = String(localized: "Search")
            item.searchField.delegate = self
            item.searchField.sendsSearchStringImmediately = true
            item.searchField.sendsWholeSearchString = false
            searchItem = item
            return item

        default:
            return nil
        }
    }

    // MARK: NSSearchFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSSearchField, field === searchItem?.searchField else { return }
        isSyncingSearch = true
        model.searchText = field.stringValue
        isSyncingSearch = false
    }
}

/// Hosts the SwiftUI detail view plus window-level sheets, confirmation dialogs, and error alerts.
struct DetailContainerView: View {
    @ObservedObject var store: ReminderStore
    @ObservedObject var model: WindowModel

    var body: some View {
        detail
            .environmentObject(store)
            .environmentObject(model)
            .sheet(item: $model.listEditor) { target in
                ListEditorView(target: target)
                    .environmentObject(store)
                    .environmentObject(model)
            }
            .confirmationDialog(
                deleteListTitle,
                isPresented: isPresenting($model.listPendingDeletion),
                presenting: model.listPendingDeletion
            ) { list in
                Button("Delete", role: .destructive) {
                    store.deleteList(list.id)
                    model.listPendingDeletion = nil
                }
            } message: { _ in
                Text("This will delete all reminders in this list.")
            }
            .confirmationDialog(
                clearCompletedTitle,
                isPresented: isPresenting($model.listPendingClear),
                presenting: model.listPendingClear
            ) { list in
                Button("Clear", role: .destructive) {
                    let ids = store.items(inList: list.id, includeCompleted: true).filter(\.isCompleted).map(\.id)
                    store.deleteReminders(ids, undoManager: model.undoManager)
                    model.listPendingClear = nil
                }
            }
            .alert(
                "Couldn’t Save the Change",
                isPresented: Binding(
                    get: { store.errorMessage != nil },
                    set: { if !$0 { store.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
    }

    @ViewBuilder
    private var detail: some View {
        switch store.access {
        case .granted:
            ReminderListView(scope: model.scope)
        case .denied:
            AccessDeniedView()
        case .notDetermined:
            Color.clear
        }
    }

    private var deleteListTitle: String {
        guard let list = model.listPendingDeletion else { return "" }
        return String(localized: "Delete “\(list.title)”?")
    }

    private var clearCompletedTitle: String {
        guard let list = model.listPendingClear else { return "" }
        let count = store.completedCount(inList: list.id)
        return String(localized: "Clear \(count) completed reminders from “\(list.title)”?")
    }

    private func isPresenting<Value>(_ binding: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { binding.wrappedValue != nil }, set: { if !$0 { binding.wrappedValue = nil } })
    }
}

/// Shown when Reminders access is denied.
struct AccessDeniedView: View {
    var body: some View {
        ContentUnavailableView {
            Label("No Access to Reminders", systemImage: "checklist")
        } description: {
            Text("Allow access in System Settings › Privacy & Security › Reminders to see and edit your reminders.")
        } actions: {
            Button("Open System Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}
