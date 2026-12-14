import AppKit
import SwiftUI

/// The main window: sidebar on the left, reminders on the right.
struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @StateObject private var model: WindowModel
    @Environment(\.undoManager) private var undoManager
    @SceneStorage("sidebarSelection") private var storedSelection = SidebarSelection.smart(.today).storageValue
    @FocusState private var searchFocused: Bool

    init(store: ReminderStore) {
        _model = StateObject(wrappedValue: WindowModel(store: store))
    }

    var body: some View {
        NavigationSplitView {
            SidebarView()
                // The sidebar buttons live in the detail toolbar instead (see `sidebarButtons`).
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: SidebarView.minimumWidth, ideal: 240, max: 360)
        } detail: {
            detail
                .toolbar { sidebarButtons }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: Text("Search"))
        .searchFocused($searchFocused)
        .background(WindowReader { model.window = $0 })
        .environmentObject(model)
        .focusedSceneObject(model)
        .onAppear {
            model.undoManager = undoManager
            if let restored = SidebarSelection(storageValue: storedSelection) {
                model.selection = restored
            }
            if store.access == .notDetermined {
                store.requestAccess()
            }
        }
        .onChange(of: undoManager) { model.undoManager = undoManager }
        .onChange(of: model.selection) {
            storedSelection = model.selection.storageValue
            model.selectedReminderIDs = []
            model.infoReminderID = nil
            if !model.searchText.isEmpty { model.searchText = "" }
        }
        .onChange(of: model.searchFocusRequest) { searchFocused = true }
        .onChange(of: store.lists) { fallBackIfListDisappeared() }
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
                store.deleteReminders(ids, undoManager: undoManager)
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

    /// Sidebar toggle and Add List, kept at the leading edge of the detail toolbar. In the sidebar's own
    /// toolbar area they would move between the two areas while the sidebar shows, and in narrow windows
    /// the toolbar would push them into its overflow menu and shrink the search field mid-animation,
    /// which drops frames. Here they stay put and the system animation runs on its own.
    @ToolbarContentBuilder
    private var sidebarButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                toggleSidebar()
            } label: {
                Label("Toggle Sidebar", systemImage: "sidebar.left")
            }
            .help("Toggle Sidebar")
            Button {
                model.listEditor = .new
            } label: {
                Label("Add List", systemImage: "list.bullet.rectangle.portrait")
            }
            .help("Add List")
            .disabled(store.access != .granted)
        }
    }

    /// Runs the system sidebar animation on this window's split view.
    private func toggleSidebar() {
        if let controller = model.window?.contentView.flatMap(Self.splitViewController(in:)) {
            controller.toggleSidebar(nil)
        } else {
            NSApp.sendAction(#selector(NSSplitViewController.toggleSidebar(_:)), to: nil, from: nil)
        }
    }

    private static func splitViewController(in view: NSView) -> NSSplitViewController? {
        if let split = view as? NSSplitView, let controller = split.delegate as? NSSplitViewController { return controller }
        for child in view.subviews {
            if let found = splitViewController(in: child) { return found }
        }
        return nil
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

    private func fallBackIfListDisappeared() {
        if let id = model.selectedListID, store.hasLoaded, store.list(id) == nil {
            model.selection = .smart(.today)
        }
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


/// Reports the window that hosts the view.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ReaderView { ReaderView(onWindow: onWindow) }
    func updateNSView(_ nsView: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        let onWindow: (NSWindow?) -> Void
        init(onWindow: @escaping (NSWindow?) -> Void) {
            self.onWindow = onWindow
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow(window)
        }
    }
}
