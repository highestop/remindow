import AppKit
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

enum InlineEditField: Equatable {
    case title
    case notes
}

/// Per-window UI state, shared with menu commands and keyboard navigation.
final class WindowModel: ObservableObject {
    let store: ReminderStore
    weak var undoManager: UndoManager?

    @Published var selection: SidebarSelection = .smart(.today)
    @Published var searchText = ""
    @Published var selectedReminderIDs: Set<String> = []
    @Published var editingReminderID: String?
    @Published var editingField: InlineEditField = .title
    @Published var infoReminderID: String?
    @Published var listEditor: ListEditorTarget?
    @Published var isWindowKey = true
    /// The window showing this model, so window-level actions reach it even when it isn't key.
    weak var window: NSWindow?
    @Published var listPendingDeletion: ReminderList?
    @Published var listPendingClear: ReminderList?
    /// Ordered IDs currently displayed in the detail pane, used for keyboard and Shift-click selection.
    var visibleReminderIDs: [String] = []
    /// Anchor item for Shift-click / Shift-arrow range selection.
    var selectionAnchorID: String?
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

    // MARK: Selection & Inline Editing

    func selectRow(_ id: String, command: Bool, shift: Bool) {
        if shift, let anchor = selectionAnchorID,
           let anchorIndex = visibleReminderIDs.firstIndex(of: anchor),
           let targetIndex = visibleReminderIDs.firstIndex(of: id) {
            editingReminderID = nil
            let range = min(anchorIndex, targetIndex)...max(anchorIndex, targetIndex)
            let rangeIDs = Set(visibleReminderIDs[range])
            if command {
                selectedReminderIDs.formUnion(rangeIDs)
            } else {
                selectedReminderIDs = rangeIDs
            }
            return
        }
        if command {
            editingReminderID = nil
            if selectedReminderIDs.contains(id) {
                selectedReminderIDs.remove(id)
            } else {
                selectedReminderIDs.insert(id)
                selectionAnchorID = id
            }
            return
        }
        if editingReminderID != id {
            editingReminderID = nil
        }
        selectedReminderIDs = [id]
        selectionAnchorID = id
    }

    func beginEditing(_ id: String, field: InlineEditField = .title) {
        guard let item = store.items.first(where: { $0.id == id }),
              store.list(item.listID)?.isWritable == true else {
            selectRow(id, command: false, shift: false)
            return
        }
        selectedReminderIDs = [id]
        selectionAnchorID = id
        editingField = field
        editingReminderID = id
    }

    func endEditing() {
        editingReminderID = nil
    }

    func beginEditingSelection() {
        guard selectedReminderIDs.count == 1, let id = selectedReminderIDs.first else { return }
        beginEditing(id, field: .title)
    }

    func moveSelection(delta: Int, extending: Bool) {
        guard !visibleReminderIDs.isEmpty else { return }
        editingReminderID = nil

        let currentIndex: Int? = {
            if let anchor = selectionAnchorID, let idx = visibleReminderIDs.firstIndex(of: anchor),
               selectedReminderIDs.contains(anchor) {
                return idx
            }
            if delta > 0 {
                return visibleReminderIDs.lastIndex { selectedReminderIDs.contains($0) }
            }
            return visibleReminderIDs.firstIndex { selectedReminderIDs.contains($0) }
        }()

        let nextIndex: Int
        if let currentIndex {
            nextIndex = max(0, min(visibleReminderIDs.count - 1, currentIndex + delta))
        } else {
            nextIndex = delta > 0 ? 0 : visibleReminderIDs.count - 1
        }
        let targetID = visibleReminderIDs[nextIndex]

        if extending {
            let anchorID = selectionAnchorID ?? targetID
            selectionAnchorID = anchorID
            if let anchorIndex = visibleReminderIDs.firstIndex(of: anchorID) {
                let range = min(anchorIndex, nextIndex)...max(anchorIndex, nextIndex)
                selectedReminderIDs = Set(visibleReminderIDs[range])
            } else {
                selectedReminderIDs = [targetID]
            }
        } else {
            selectedReminderIDs = [targetID]
            selectionAnchorID = targetID
        }
    }

    func selectAllVisible() {
        guard !visibleReminderIDs.isEmpty else { return }
        editingReminderID = nil
        selectedReminderIDs = Set(visibleReminderIDs)
        selectionAnchorID = visibleReminderIDs.first
    }

    func clearSelection() {
        editingReminderID = nil
        selectedReminderIDs = []
        selectionAnchorID = nil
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
        editingReminderID = nil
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
        editingReminderID = nil
        infoReminderID = selectedReminderIDs.first
    }

    func deleteSelection() {
        let ids = Array(selectedReminderIDs)
        guard !ids.isEmpty else { return }
        editingReminderID = nil
        store.deleteReminders(ids, undoManager: undoManager)
        selectedReminderIDs = []
        selectionAnchorID = nil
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
