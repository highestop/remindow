import SwiftUI

/// Smart-list tiles followed by the user's lists, grouped by account when there is more than one.
struct SidebarView: View {
    @Binding var width: SidebarWidth

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    var body: some View {
        List(selection: listSelection) {
            if store.access == .granted {
                SmartListColumn(width: width)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 10, trailing: 0))
                    .listRowSeparator(.hidden)
                    .selectionDisabled()

                ForEach(listGroups, id: \.id) { group in
                    Section {
                        ForEach(group.lists) { list in
                            ListRow(list: list, count: store.incompleteCount(inList: list.id), width: width)
                                .tag(list.id)
                                .contextMenu { listMenu(list) }
                        }
                    } header: {
                        // The compact column has no room for account names.
                        if width == .wide {
                            Text(group.title)
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .background(SidebarWidthSnapper(width: $width))
        .safeAreaInset(edge: .bottom) { addListButton }
    }

    private var addListButton: some View {
        Button {
            model.listEditor = .new
        } label: {
            Label("Add List", systemImage: "plus.circle")
        }
        .labelStyle(AddListLabelStyle(compact: width == .compact))
        .buttonStyle(.borderless)
        .help("Add List")
        .disabled(store.access != .granted)
        .frame(maxWidth: .infinity, alignment: width == .compact ? .center : .leading)
        .padding(.horizontal, SidebarWidth.horizontalInset)
        .padding(.vertical, 10)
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

/// One column of smart-list cards with a fixed width for each sidebar width.
struct SmartListColumn: View {
    let width: SidebarWidth

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    var body: some View {
        VStack(spacing: 8) {
            ForEach(SmartList.allCases) { smartList in
                SmartListTile(
                    smartList: smartList,
                    count: store.count(of: smartList),
                    isSelected: model.selection == .smart(smartList) && model.searchText.isEmpty,
                    day: store.calendar.component(.day, from: store.now),
                    width: width
                ) {
                    model.selection = .smart(smartList)
                    model.searchText = ""
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Icon only in the compact sidebar, icon and title in the wide one.
private struct AddListLabelStyle: LabelStyle {
    let compact: Bool

    func makeBody(configuration: Configuration) -> some View {
        if compact {
            configuration.icon
                .font(.system(size: 16))
        } else {
            HStack(spacing: 6) {
                configuration.icon
                configuration.title
            }
        }
    }
}

/// A list row in the sidebar: icon and count when compact, icon, name, and count when wide.
struct ListRow: View {
    let list: ReminderList
    let count: Int
    let width: SidebarWidth

    var body: some View {
        HStack(spacing: 8) {
            ListIcon(color: list.swiftUIColor)
            if width == .wide {
                Text(list.title)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 3)
        .help(width == .compact ? list.title : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(list.title), \(count) reminders"))
    }
}
