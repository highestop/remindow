import SwiftUI

/// What the sidebar has selected.
enum SidebarSelection: Hashable {
    case smart(SmartList)
    case list(String)

    var storageValue: String {
        switch self {
        case let .smart(smartList): return "smart:\(smartList.rawValue)"
        case let .list(id): return "list:\(id)"
        }
    }

    init?(storageValue: String) {
        if storageValue.hasPrefix("smart:"), let smartList = SmartList(rawValue: String(storageValue.dropFirst(6))) {
            self = .smart(smartList)
        } else if storageValue.hasPrefix("list:") {
            self = .list(String(storageValue.dropFirst(5)))
        } else {
            return nil
        }
    }
}

/// What the main pane shows.
enum ReminderScope: Equatable {
    case smart(SmartList)
    case list(String)
    case search(String)
}

enum ListEditorTarget: Identifiable, Equatable {
    case new
    case edit(String)

    var id: String {
        switch self {
        case .new: return "new"
        case let .edit(listID): return listID
        }
    }
}

/// Per-window UI state, shared with menu commands through the focused scene.
final class WindowModel: ObservableObject {
    let store: ReminderStore
    weak var undoManager: UndoManager?

    @Published var selection: SidebarSelection = .smart(.today)
    @Published var searchText = ""
    @Published var selectedReminderIDs: Set<String> = []
    @Published var infoReminderID: String?
    @Published var listEditor: ListEditorTarget?
    /// The window showing this model, so window-level actions reach it even when it isn't key.
    weak var window: NSWindow?
    @Published var listPendingDeletion: ReminderList?
    @Published var listPendingClear: ReminderList?
    /// Incremented to ask the visible list to start a new reminder.
    @Published private(set) var newReminderRequest = 0
    /// Incremented to move focus to the search field.
    @Published private(set) var searchFocusRequest = 0
    /// UI preference kept locally: lists that show their completed reminders.
    @Published var listsShowingCompleted: Set<String> {
        didSet { UserDefaults.standard.set(Array(listsShowingCompleted), forKey: Self.showCompletedKey) }
    }

    private static let showCompletedKey = "listsShowingCompleted"

    init(store: ReminderStore) {
        self.store = store
        listsShowingCompleted = Set(UserDefaults.standard.stringArray(forKey: Self.showCompletedKey) ?? [])
    }

    var scope: ReminderScope {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty { return .search(query) }
        switch selection {
        case let .smart(smartList): return .smart(smartList)
        case let .list(id): return .list(id)
        }
    }

    var selectedListID: String? {
        if case let .list(id) = selection { return id }
        return nil
    }

    // MARK: Commands

    var canCreateReminder: Bool {
        guard store.access == .granted else { return false }
        switch scope {
        case let .smart(smartList):
            return smartList.newReminderSchedule(now: store.now, calendar: store.calendar) != nil
        case let .list(id):
            return store.list(id)?.isWritable ?? false
        case .search:
            return false
        }
    }

    func requestNewReminder() {
        guard canCreateReminder else { return }
        newReminderRequest += 1
    }

    func requestSearchFocus() {
        searchFocusRequest += 1
    }

    var selectedItems: [ReminderItem] {
        store.items.filter { selectedReminderIDs.contains($0.id) }
    }

    /// Completes the selection, or reopens it when every selected reminder is already completed.
    func toggleCompletionOfSelection() {
        let selected = selectedItems
        guard !selected.isEmpty else { return }
        let complete = selected.contains { !$0.isCompleted }
        store.setCompleted(complete, ids: selected.map(\.id), undoManager: undoManager)
    }

    var selectionIsAllCompleted: Bool {
        let selected = selectedItems
        return !selected.isEmpty && selected.allSatisfy(\.isCompleted)
    }

    func showInfoForSelection() {
        guard selectedReminderIDs.count == 1 else { return }
        infoReminderID = selectedReminderIDs.first
    }

    func deleteSelection() {
        let ids = Array(selectedReminderIDs)
        guard !ids.isEmpty else { return }
        store.deleteReminders(ids, undoManager: undoManager)
        selectedReminderIDs = []
    }

    var isShowingCompletedInList: Bool {
        guard let id = selectedListID else { return false }
        return listsShowingCompleted.contains(id)
    }

    func toggleShowCompleted() {
        guard let id = selectedListID else { return }
        if listsShowingCompleted.contains(id) {
            listsShowingCompleted.remove(id)
        } else {
            listsShowingCompleted.insert(id)
        }
    }
}
