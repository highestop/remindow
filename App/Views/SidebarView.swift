import SwiftUI

/// Smart-list tiles followed by the user's lists, grouped by account when there is more than one.
struct SidebarView: View {
    /// Narrowest sidebar that still shows a whole tile (glyph, the longest title, a three-digit count)
    /// with some room to spare. Narrower drags collapse the sidebar, as in the system app.
    static let minimumWidth: CGFloat = 220

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    var body: some View {
        List(selection: listSelection) {
            if store.access == .granted {
                // Default row insets, as for list rows, so tile edges line up with list icons and counts.
                SmartListColumn()
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                    .listRowSeparator(.hidden)
                    .selectionDisabled()

                ForEach(listGroups, id: \.id) { group in
                    Section(group.title) {
                        ForEach(group.lists) { list in
                            ListRow(list: list, count: store.incompleteCount(inList: list.id))
                                .tag(list.id)
                                .contextMenu { listMenu(list) }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .toolbar {
            ToolbarItem {
                Button {
                    model.listEditor = .new
                } label: {
                    Label("Add List", systemImage: "list.bullet.rectangle.portrait")
                }
                .help("Add List")
                .disabled(store.access != .granted)
            }
        }
    }

    private var listSelection: Binding<String?> {
        Binding(
            get: { model.selectedListID },
            set: { id in
                if let id { model.selection = .list(id) }
            }
        )
    }

    private struct ListGroup {
        var id: String
        var title: String
        var lists: [ReminderList]
    }

    private var listGroups: [ListGroup] {
        var order: [String] = []
        var grouped: [String: [ReminderList]] = [:]
        for list in store.lists {
            if grouped[list.sourceID] == nil { order.append(list.sourceID) }
            grouped[list.sourceID, default: []].append(list)
        }
        if order.count <= 1 {
            return [ListGroup(id: "my-lists", title: String(localized: "My Lists"), lists: store.lists)]
        }
        return order.map { sourceID in
            let lists = grouped[sourceID] ?? []
            return ListGroup(id: sourceID, title: lists.first?.sourceTitle ?? "", lists: lists)
        }
    }

    @ViewBuilder
    private func listMenu(_ list: ReminderList) -> some View {
        Button("Show List Info") { model.listEditor = .edit(list.id) }
            .disabled(!list.isWritable)
        Divider()
        Button("Delete", role: .destructive) { model.listPendingDeletion = list }
            .disabled(!list.isWritable)
    }
}

/// The smart-list tiles, one per row.
struct SmartListColumn: View {
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    var body: some View {
        VStack(spacing: 8) {
            ForEach(SmartList.allCases) { smartList in
                SmartListTile(
                    smartList: smartList,
                    count: store.count(of: smartList),
                    isSelected: model.selection == .smart(smartList) && model.searchText.isEmpty,
                    day: store.calendar.component(.day, from: store.now)
                ) {
                    model.selection = .smart(smartList)
                    model.searchText = ""
                }
            }
        }
    }
}

/// A list row in the sidebar.
struct ListRow: View {
    let list: ReminderList
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            ListIcon(color: list.swiftUIColor)
            Text(list.title)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
