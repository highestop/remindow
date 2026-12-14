import SwiftUI

/// The main pane: a large colored title, the reminders, and inline entry for a new reminder.
struct ReminderListView: View {
    let scope: ReminderScope

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @Environment(\.undoManager) private var undoManager

    @ViewState private var isAddingReminder = false
    @ViewState private var newTitle = ""
    @FocusState private var newTitleFocused: Bool

    var body: some View {
        let content = makeContent()
        List(selection: $model.selectedReminderIDs) {
            header(content)
            if case let .list(listID) = scope, let list = store.list(listID) {
                completedBar(list)
            }
            if content.groups.count == 1 && content.groups[0].title == nil {
                rows(content.groups[0].items, showsList: content.showsListName)
            } else {
                ForEach(content.groups, id: \.id) { group in
                    Section {
                        rows(group.items, showsList: false)
                    } header: {
                        Text(group.title ?? "")
                            .font(.headline)
                            .foregroundStyle(group.color ?? .secondary)
                    }
                }
            }
            if isAddingReminder {
                newReminderRow(color: content.newReminderColor)
            }
            blankArea(canCreate: content.canCreate)
        }
        .listStyle(.plain)
        .overlay {
            if content.isEmpty && !isAddingReminder && store.hasLoaded {
                Text(content.emptyText)
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .allowsHitTesting(false)
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            ReminderContextMenu(ids: ids)
        } primaryAction: { ids in
            if ids.count == 1 { model.infoReminderID = ids.first }
        }
        .onDeleteCommand { model.deleteSelection() }
        .navigationTitle(content.title)
        .toolbar(removing: .title)
        .toolbar {
            // The system app keeps New Reminder and Search together at the trailing edge.
            ToolbarSpacer(.flexible)
            ToolbarItem {
                Button {
                    startNewReminder()
                } label: {
                    Label("New Reminder", systemImage: "plus")
                }
                .help("New Reminder")
                .disabled(!content.canCreate)
            }
        }
        .onChange(of: model.newReminderRequest) { startNewReminder() }
        .onChange(of: scope) {
            isAddingReminder = false
            newTitle = ""
        }
        .onChange(of: newTitleFocused) {
            if !newTitleFocused && isAddingReminder { commitNewReminder(continueEditing: false) }
        }
    }

    // MARK: Content

    private struct ReminderGroup {
        var id: String
        var title: String?
        var color: Color?
        var items: [ReminderItem]
    }

    private struct Content {
        var title: String
        var color: Color
        var groups: [ReminderGroup]
        var showsListName: Bool
        var canCreate: Bool
        var newReminderColor: Color
        var emptyText: LocalizedStringKey

        var isEmpty: Bool { groups.allSatisfy { $0.items.isEmpty } }
    }

    private func makeContent() -> Content {
        let defaultColor = store.defaultListID.flatMap(store.list)?.swiftUIColor ?? .accentColor
        switch scope {
        case let .smart(smartList):
            let items = store.items(in: smartList)
            return Content(
                title: smartList.titleText,
                color: smartList.color,
                groups: [ReminderGroup(id: "all", items: items)],
                showsListName: true,
                canCreate: model.canCreateReminder,
                newReminderColor: defaultColor,
                emptyText: smartList == .completed ? "No Completed Reminders" : "No Reminders"
            )
        case let .list(listID):
            let list = store.list(listID)
            let showCompleted = model.listsShowingCompleted.contains(listID)
            return Content(
                title: list?.title ?? "",
                color: list?.swiftUIColor ?? .accentColor,
                groups: [ReminderGroup(id: listID, items: store.items(inList: listID, includeCompleted: showCompleted))],
                showsListName: false,
                canCreate: model.canCreateReminder,
                newReminderColor: list?.swiftUIColor ?? .accentColor,
                emptyText: "No Reminders"
            )
        case let .search(query):
            let results = store.searchResults(query)
            let groups = store.lists.compactMap { list -> ReminderGroup? in
                let items = results.filter { $0.listID == list.id }
                guard !items.isEmpty else { return nil }
                return ReminderGroup(id: list.id, title: list.title, color: list.swiftUIColor, items: items)
            }
            return Content(
                title: String(localized: "Results for “\(query)”"),
                color: .secondary,
                groups: groups,
                showsListName: false,
                canCreate: false,
                newReminderColor: defaultColor,
                emptyText: "No Results"
            )
        }
    }

    // MARK: Rows

    /// The large colored title. The system app shows no count next to it.
    /// Content inset that matches the system app's margins.
    static let rowInsets = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    private func header(_ content: Content) -> some View {
        Text(content.title)
            .font(.system(size: scopeIsSearch ? 24 : 34, weight: .bold))
            .foregroundStyle(content.color)
            .lineLimit(1)
            .padding(.top, 6)
            .padding(.bottom, 4)
            .listRowInsets(Self.rowInsets)
            .listRowSeparator(.hidden)
            .selectionDisabled()
            .accessibilityAddTraits(.isHeader)
    }

    private var scopeIsSearch: Bool {
        if case .search = scope { return true }
        return false
    }

    private func completedBar(_ list: ReminderList) -> some View {
        let count = store.completedCount(inList: list.id)
        let isShowing = model.listsShowingCompleted.contains(list.id)
        return HStack(spacing: 6) {
            Text("\(count) Completed")
            Text("•")
            Button("Clear") { model.listPendingClear = list }
                .buttonStyle(.plain)
                .foregroundStyle(count > 0 && list.isWritable ? Color.accentColor : Color.secondary)
                .disabled(count == 0 || !list.isWritable)
            Spacer()
            Button(isShowing ? "Hide" : "Show") { model.toggleShowCompleted() }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.bottom, 4)
        .listRowInsets(Self.rowInsets)
        .listRowSeparator(.hidden)
        .selectionDisabled()
    }

    private func rows(_ items: [ReminderItem], showsList: Bool) -> some View {
        ForEach(items) { item in
            ReminderRow(item: item, showsList: showsList, omitsToday: scope == .smart(.today))
                .tag(item.id)
                .listRowInsets(Self.rowInsets)
                .listRowSeparator(.hidden)
        }
    }

    private func newReminderRow(color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CompletionButton(isCompleted: false, color: color, isEnabled: false) {}
                .padding(.top, 1)
            TextField("", text: $newTitle, axis: .vertical)
                .textFieldStyle(.plain)
                .focused($newTitleFocused)
                .onSubmit { commitNewReminder(continueEditing: true) }
                .onExitCommand { cancelNewReminder() }
                .accessibilityLabel("New Reminder")
        }
        .padding(.vertical, 7)
        .listRowInsets(Self.rowInsets)
        .listRowSeparator(.hidden)
        .selectionDisabled()
        .id("new-reminder")
    }

    /// Clicking the empty space below the reminders starts a new one, as in the system app.
    private func blankArea(canCreate: Bool) -> some View {
        Color.clear
            .frame(height: 160)
            .contentShape(Rectangle())
            .onTapGesture {
                if canCreate && !isAddingReminder {
                    startNewReminder()
                } else {
                    model.selectedReminderIDs = []
                }
            }
            .listRowSeparator(.hidden)
            .selectionDisabled()
            .accessibilityHidden(true)
    }

    // MARK: New reminders

    private func startNewReminder() {
        guard model.canCreateReminder else { return }
        model.selectedReminderIDs = []
        isAddingReminder = true
        newTitle = ""
        DispatchQueue.main.async { newTitleFocused = true }
    }

    private func commitNewReminder(continueEditing: Bool) {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        newTitle = ""
        if !title.isEmpty {
            store.createReminder(
                title: title,
                listID: newReminderListID,
                schedule: newReminderSchedule,
                undoManager: undoManager
            )
        }
        if continueEditing && !title.isEmpty {
            DispatchQueue.main.async { newTitleFocused = true }
        } else {
            isAddingReminder = false
        }
    }

    private func cancelNewReminder() {
        newTitle = ""
        isAddingReminder = false
    }

    private var newReminderListID: String? {
        if case let .list(id) = scope { return id }
        return store.defaultListID
    }

    private var newReminderSchedule: ReminderSchedule {
        if case let .smart(smartList) = scope {
            return smartList.newReminderSchedule(now: store.now, calendar: store.calendar) ?? ReminderSchedule()
        }
        return ReminderSchedule()
    }
}

/// Actions for the reminders under the pointer or in the selection.
struct ReminderContextMenu: View {
    let ids: Set<String>

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let items = store.items.filter { ids.contains($0.id) }
        if !items.isEmpty {
            let allCompleted = items.allSatisfy(\.isCompleted)
            if items.count == 1 {
                Button("Show Info") { model.infoReminderID = items[0].id }
            }
            Button(allCompleted ? "Mark as Incomplete" : "Mark as Completed") {
                store.setCompleted(!allCompleted, ids: items.map(\.id), undoManager: undoManager)
            }
            moveMenu(items)
            Divider()
            Button("Delete", role: .destructive) {
                store.deleteReminders(items.map(\.id), undoManager: undoManager)
                model.selectedReminderIDs.subtract(ids)
            }
        }
    }

    /// Lists in the same account as every selected reminder.
    @ViewBuilder
    private func moveMenu(_ items: [ReminderItem]) -> some View {
        let sources = Set(items.compactMap { store.list($0.listID)?.sourceID })
        let targets = store.lists.filter { $0.isWritable && sources == [$0.sourceID] }
        if sources.count == 1 && targets.count > 1 {
            Menu("Move To") {
                ForEach(targets) { list in
                    Button(list.title) {
                        let name = String(localized: "Move To \(list.title)")
                        undoManager?.beginUndoGrouping()
                        for item in items where item.listID != list.id {
                            store.apply(ReminderChanges(listID: list.id), to: item.id, undoManager: undoManager, actionName: name)
                        }
                        undoManager?.endUndoGrouping()
                    }
                    .disabled(items.allSatisfy { $0.listID == list.id })
                }
            }
        }
    }
}
