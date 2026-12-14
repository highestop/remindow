import AppKit
import SwiftUI

/// The main pane: a large rounded colored title, native-matched neutral selection & hairline separators,
/// inline title/notes editing, and inline entry for new reminders.
struct ReminderListView: View {
    let scope: ReminderScope

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    @ViewState private var isAddingReminder = false
    @ViewState private var newTitle = ""
    @ViewState private var newNotes = ""
    @FocusState private var newFieldFocus: NewReminderField?

    private enum NewReminderField: Hashable {
        case title
        case notes
    }

    var body: some View {
        let content = makeContent()
        let orderedIDs = content.groups.flatMap { $0.items.map(\.id) }

        GeometryReader { proxy in
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        header(content)

                        if case let .list(listID) = scope, let list = store.list(listID) {
                            completedBar(list, tint: content.color)
                        }

                        if content.groups.count == 1 && content.groups[0].title == nil {
                            rows(content.groups[0].items, showsList: content.showsListName)
                        } else {
                            ForEach(content.groups, id: \.id) { group in
                                groupHeader(group)
                                rows(group.items, showsList: false)
                            }
                        }

                        if isAddingReminder {
                            newReminderRow(color: content.newReminderColor)
                        }

                        // Empty area below rows fills the remaining viewport height.
                        Color.clear
                            .frame(minHeight: max(120, proxy.size.height - 260))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                handleBlankAreaTap(canCreate: content.canCreate)
                            }
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: proxy.size.height, alignment: .topLeading)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .onChange(of: model.selectedReminderIDs) {
                    if model.selectedReminderIDs.count == 1, let id = model.selectedReminderIDs.first {
                        scrollProxy.scrollTo(id)
                    }
                }
            }
        }
        .overlay {
            if content.isEmpty && !isAddingReminder && store.hasLoaded {
                Text(content.emptyText)
                    .font(.system(size: 20, weight: .regular, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            model.visibleReminderIDs = orderedIDs
        }
        .onChange(of: orderedIDs) {
            model.visibleReminderIDs = orderedIDs
            let visibleSet = Set(orderedIDs)
            let pruned = model.selectedReminderIDs.intersection(visibleSet)
            if pruned != model.selectedReminderIDs {
                model.selectedReminderIDs = pruned
            }
            if let editing = model.editingReminderID, !visibleSet.contains(editing) {
                model.editingReminderID = nil
            }
        }
        .onChange(of: model.newReminderRequest) { startNewReminder() }
        .onChange(of: scope) {
            isAddingReminder = false
            newTitle = ""
            newNotes = ""
            newFieldFocus = nil
            model.endEditing()
        }
        .onChange(of: newFieldFocus) {
            if newFieldFocus == nil && isAddingReminder {
                DispatchQueue.main.async {
                    if newFieldFocus == nil && isAddingReminder {
                        commitNewReminder(continueEditing: false)
                    }
                }
            }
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
        let defaultColor = store.defaultListID.flatMap(store.list)?.swiftUIColor ?? Color(nsColor: RemindersPalette.blue)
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
                color: list?.swiftUIColor ?? Color(nsColor: RemindersPalette.blue),
                groups: [ReminderGroup(id: listID, items: store.items(inList: listID, includeCompleted: showCompleted))],
                showsListName: false,
                canCreate: model.canCreateReminder,
                newReminderColor: list?.swiftUIColor ?? Color(nsColor: RemindersPalette.blue),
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

    // MARK: Parts

    static let horizontalPadding: CGFloat = 20
    /// Aligns hairline separators with the start of reminder titles (20 margin + 17 circle + 10 gap).
    static let separatorLeadingInset: CGFloat = 47

    /// Large rounded colored header, matching system Reminders (`34pt Bold Rounded`).
    private func header(_ content: Content) -> some View {
        Text(content.title)
            .font(.system(size: scopeIsSearch ? 26 : 34, weight: .bold, design: .rounded))
            .foregroundStyle(content.color)
            .lineLimit(1)
            .padding(.horizontal, Self.horizontalPadding)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private var scopeIsSearch: Bool {
        if case .search = scope { return true }
        return false
    }

    private func completedBar(_ list: ReminderList, tint: Color) -> some View {
        let count = store.completedCount(inList: list.id)
        let isShowing = model.listsShowingCompleted.contains(list.id)
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("\(count) Completed")
                Text("•")
                Button("Clear") { model.listPendingClear = list }
                    .buttonStyle(.plain)
                    .foregroundStyle(count > 0 && list.isWritable ? tint : Color.secondary.opacity(0.6))
                    .disabled(count == 0 || !list.isWritable)
                Spacer()
                Button(isShowing ? "Hide" : "Show") { model.toggleShowCompleted() }
                    .buttonStyle(.plain)
                    .foregroundStyle(tint)
            }
            .font(.system(size: 13, weight: .regular, design: .rounded))
            .foregroundStyle(.secondary)
            Divider()
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.bottom, 4)
    }

    private func groupHeader(_ group: ReminderGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(group.title ?? "")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(group.color ?? .secondary)
            Divider()
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.top, 14)
        .padding(.bottom, 2)
    }

    private func rows(_ items: [ReminderItem], showsList: Bool) -> some View {
        ForEach(items) { item in
            ReminderRow(item: item, showsList: showsList, omitsToday: scope == .smart(.today))
                .id(item.id)
                .contextMenu {
                    ReminderContextMenu(ids: contextMenuIDs(for: item.id))
                }
        }
    }

    private func contextMenuIDs(for clickedID: String) -> Set<String> {
        model.selectedReminderIDs.contains(clickedID) ? model.selectedReminderIDs : [clickedID]
    }

    private func newReminderRow(color: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                CompletionButton(isCompleted: false, color: color, isEnabled: false) {}
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    TextField("", text: $newTitle, axis: .vertical)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .textFieldStyle(.plain)
                        .focused($newFieldFocus, equals: .title)
                        .onSubmit { commitNewReminder(continueEditing: true) }
                        .onExitCommand { cancelNewReminder() }
                        .accessibilityLabel("New Reminder")

                    TextField("", text: $newNotes, prompt: Text("Notes"), axis: .vertical)
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                        .textFieldStyle(.plain)
                        .focused($newFieldFocus, equals: .notes)
                        .onExitCommand { cancelNewReminder() }
                }
            }
            .padding(.horizontal, Self.horizontalPadding)
            .padding(.vertical, 8)
            .background(Color(nsColor: model.isWindowKey ? RemindersPalette.focusedRowSelection : RemindersPalette.unfocusedRowSelection))

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 1)
                .padding(.leading, Self.separatorLeadingInset)
                .padding(.trailing, Self.horizontalPadding)
        }
        .id("new-reminder")
    }

    private func handleBlankAreaTap(canCreate: Bool) {
        if isAddingReminder {
            newFieldFocus = nil
            commitNewReminder(continueEditing: false)
            return
        }
        if model.editingReminderID != nil {
            model.window?.makeFirstResponder(nil)
            model.endEditing()
            return
        }
        if canCreate {
            startNewReminder()
        } else {
            model.window?.makeFirstResponder(nil)
            model.clearSelection()
        }
    }

    // MARK: New reminders

    private func startNewReminder() {
        guard model.canCreateReminder else { return }
        model.clearSelection()
        isAddingReminder = true
        newTitle = ""
        newNotes = ""
        DispatchQueue.main.async { newFieldFocus = .title }
    }

    private func commitNewReminder(continueEditing: Bool) {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = newNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        newTitle = ""
        newNotes = ""
        if !title.isEmpty {
            store.createReminder(
                title: title,
                notes: notes.isEmpty ? nil : notes,
                listID: newReminderListID,
                schedule: newReminderSchedule,
                undoManager: model.undoManager
            )
        }
        if continueEditing && !title.isEmpty {
            DispatchQueue.main.async { newFieldFocus = .title }
        } else {
            isAddingReminder = false
            newFieldFocus = nil
        }
    }

    private func cancelNewReminder() {
        newTitle = ""
        newNotes = ""
        isAddingReminder = false
        newFieldFocus = nil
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

    var body: some View {
        let items = store.items.filter { ids.contains($0.id) }
        if !items.isEmpty {
            let allCompleted = items.allSatisfy(\.isCompleted)
            if items.count == 1 {
                Button("Show Info") {
                    model.selectRow(items[0].id, command: false, shift: false)
                    model.infoReminderID = items[0].id
                }
            }
            Button(allCompleted ? "Mark as Incomplete" : "Mark as Completed") {
                store.setCompleted(!allCompleted, ids: items.map(\.id), undoManager: model.undoManager)
            }
            moveMenu(items)
            Divider()
            Button("Delete", role: .destructive) {
                store.deleteReminders(items.map(\.id), undoManager: model.undoManager)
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
                        model.undoManager?.beginUndoGrouping()
                        for item in items where item.listID != list.id {
                            store.apply(ReminderChanges(listID: list.id), to: item.id, undoManager: model.undoManager, actionName: name)
                        }
                        model.undoManager?.endUndoGrouping()
                    }
                    .disabled(items.allSatisfy { $0.listID == list.id })
                }
            }
        }
    }
}
