import AppKit
import SwiftUI

// Use the property-wrapper API without depending on the newest SDK macro plugin.
typealias UIState<Value> = SwiftUI.State<Value>

struct MainView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @UIState private var status: TaskStatus? = .focus
    @AppStorage("selectedReminderList") private var selectedListID = ""
    @AppStorage("groupRemindersByList") private var grouped = false
    @UIState private var searchText = ""
    @UIState private var selectedItemID: String?
    @UIState private var editor: ReminderEditTarget?
    @UIState private var showListManager = false
    @UIState private var showNewList = false
    @UIState private var pendingDelete: ReminderItem?
    @UIState private var busyIDs: Set<String> = []
    @UIState private var errorMessage: String?
    @UIState private var undoCompletion: CompletionUndo?
    @UIState private var collapsedGroups: Set<String> = []
    @UIState private var quickTitle = ""
    @UIState private var quickError: String?
    @UIState private var quickSaving = false
    @UIState private var showQuickEntry = false
    @UIState private var quickHasDraft = false
    @UIState private var quickKind: ScheduleKind = .single
    @UIState private var quickStart = Date()
    @UIState private var quickDue = Date()
    @UIState private var quickListID = ""
    @UIState private var showSchedule = false
    @FocusState private var quickFocused: Bool
    @FocusState private var listFocused: Bool

    private var currentStatus: TaskStatus { status ?? .focus }
    private var selectedList: ReminderList? { store.lists.first { $0.id == selectedListID } }
    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var stateItems: [ReminderItem] {
        store.items.filter { $0.status(on: store.today) == currentStatus }
    }
    private var scopedItems: [ReminderItem] {
        stateItems.filter { selectedListID.isEmpty || $0.calendarID == selectedListID }
    }
    private var visibleItems: [ReminderItem] {
        let matching = scopedItems.filter { item in
            query.isEmpty || item.title.localizedStandardContains(query) ||
                item.notes.localizedStandardContains(query) ||
                listName(item.calendarID).localizedStandardContains(query)
        }
        return ReminderRules.sorted(matching, status: currentStatus)
    }
    private var newListID: String? {
        selectedListID.isEmpty ? store.defaultListID : selectedListID
    }
    private var newList: ReminderList? { store.lists.first { $0.id == (quickListID.isEmpty ? newListID : quickListID) } }
    private var newKind: ScheduleKind { currentStatus == .unscheduled ? .unscheduled : .single }
    private var newDay: Day {
        guard currentStatus == .future,
              let tomorrow = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: store.today.date)
        else { return store.today }
        return Day(tomorrow)
    }
    private var offersQuickEntry: Bool {
        [.focus, .future, .unscheduled].contains(currentStatus)
    }
    private var showsComposer: Bool {
        query.isEmpty && showQuickEntry
    }
    private var canQuickSave: Bool {
        !quickSaving && !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        newList?.isWritable == true && (quickKind != .range || Day(quickStart) <= Day(quickDue))
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 220, max: 280)
                .toolbar {
                    ToolbarItem {
                        Button("新建列表", systemImage: "rectangle.stack.badge.plus") { showNewList = true }
                            .disabled(!store.permissionGranted)
                            .help("新建列表")
                            .accessibilityIdentifier("list.new")
                    }
                }
        } detail: {
            detail
                .toolbar {
                    if #available(macOS 26.0, *) { ToolbarSpacer(.flexible) }
                    ToolbarItem {
                        Button("新建事项", systemImage: "plus", action: beginNewItem)
                            .keyboardShortcut("n", modifiers: .command)
                            .disabled(!store.permissionGranted)
                            .help("新建事项（⌘N）")
                            .accessibilityIdentifier("reminder.new")
                    }
                }
        }
        .frame(minWidth: 680, minHeight: 520)
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索")
        .sheet(item: $editor, onDismiss: { if showQuickEntry { quickFocused = true } }) { target in
            ReminderEditor(original: target.item, initialListID: target.listID,
                           initialTitle: target.title, initialKind: target.kind, initialDay: target.day,
                           initialStart: target.start, initialDue: target.due,
                           onSave: {
                if target.usesQuickDraft && quickTitle == target.title {
                    quickTitle = ""
                    quickError = nil
                    quickHasDraft = false
                    showQuickEntry = false
                }
            })
            .environmentObject(store)
        }
        .sheet(isPresented: $showListManager) {
            ListManagerView().environmentObject(store)
        }
        .sheet(isPresented: $showNewList) {
            ListEditor(original: nil).environmentObject(store)
        }
        .alert("删除提醒事项？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { item in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { deleteReminder(item) }
        } message: { item in
            Text("“\(item.title)”将从系统提醒事项中删除，并同步到其他设备。")
        }
        .onChange(of: store.lists) { _, lists in
            if !selectedListID.isEmpty && !lists.contains(where: { $0.id == selectedListID }) {
                selectedListID = ""
            }
        }
        .onChange(of: status) { _, _ in selectedItemID = nil; quickError = nil }
        .onChange(of: selectedListID) { _, _ in selectedItemID = nil; quickError = nil }
        .onChange(of: searchText) { _, _ in selectedItemID = nil }
        .onChange(of: quickTitle) { _, title in if !title.isEmpty { quickHasDraft = true } }
        .onChange(of: quickKind) { _, _ in quickHasDraft = true }
        .onChange(of: quickStart) { _, _ in quickHasDraft = true }
        .onChange(of: quickDue) { _, _ in quickHasDraft = true }
        .onChange(of: quickListID) { _, _ in quickHasDraft = true }
        .onChange(of: selectedItemID) { _, itemID in
            guard itemID != nil, editor == nil else { return }
            quickFocused = false
            listFocused = true
        }
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach([TaskStatus.focus, .future, .overdue, .completed]) { view in
                        statusTile(view)
                    }
                }
                VStack(spacing: 1) {
                    auxiliaryStatus(.unscheduled)
                    if store.items.contains(where: { $0.status(on: store.today) == .needsReview }) {
                        auxiliaryStatus(.needsReview)
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("我的列表").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button { showListManager = true } label: {
                            Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 22)
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("管理列表").accessibilityLabel("管理列表")
                    }.padding(.horizontal, 8)
                    Button { selectedListID = "" } label: {
                        sidebarListLabel("所有列表", color: .gray, symbol: "tray.fill", count: stateItems.count,
                                         selected: selectedListID.isEmpty)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("list.all")
                    ForEach(store.lists) { list in
                        Button { selectedListID = list.id } label: {
                            sidebarListLabel(listName(list.id), color: reminderColor(list.colorHex), symbol: "list.bullet",
                                             count: stateItems.filter { $0.calendarID == list.id }.count,
                                             selected: selectedListID == list.id)
                        }
                        .buttonStyle(.plain).help(list.displayTitle)
                        .accessibilityIdentifier("list.filter.\(list.id)")
                        .contextMenu { Button("管理列表…") { showListManager = true } }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 16)
        }
        .contentMargins(.top, 0, for: .scrollContent)
        .accessibilityIdentifier("sidebar.navigation")
    }

    private func statusColor(_ view: TaskStatus) -> Color {
        switch view {
        case .focus: return .blue
        case .future: return .red
        case .overdue: return Color(nsColor: .darkGray)
        case .completed: return Color(nsColor: .systemGray)
        case .unscheduled: return .orange
        case .needsReview: return .red
        }
    }

    private func statusSymbol(_ view: TaskStatus) -> String {
        switch view {
        case .focus: return "calendar"
        case .future: return "calendar"
        case .overdue: return "tray.fill"
        case .completed: return "checkmark"
        default: return view.symbol
        }
    }

    private func tileColor(_ view: TaskStatus) -> Color {
        switch view {
        case .focus: return Color(red: 0.46, green: 0.63, blue: 0.90)
        case .future: return Color(red: 0.94, green: 0.47, blue: 0.45)
        case .overdue: return Color(red: 0.36, green: 0.36, blue: 0.36)
        case .completed: return Color(red: 0.51, green: 0.56, blue: 0.58)
        default: return statusColor(view)
        }
    }

    private func statusTile(_ view: TaskStatus) -> some View {
        let count = store.items.filter { $0.status(on: store.today) == view }.count
        return Button { status = view; selectedListID = "" } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: statusSymbol(view)).font(.system(size: 17, weight: .semibold))
                    Spacer(minLength: 2)
                    Text("\(count)").font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit()
                }
                Text(view.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(tileColor(view).gradient, in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                if currentStatus == view {
                    RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.15), lineWidth: 3)
                        .padding(-3)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(view.title)，全部列表 \(count) 项")
        .accessibilityValue(currentStatus == view ? "已选中" : "未选中")
        .accessibilityIdentifier("status.\(view.rawValue)")
    }

    private func auxiliaryStatus(_ view: TaskStatus) -> some View {
        Button { status = view; selectedListID = "" } label: {
            HStack(spacing: 10) {
                Image(systemName: view.symbol).font(.system(size: 14)).frame(width: 24)
                Text(view.title).font(.system(size: 13))
                Spacer(minLength: 4)
                Text("\(store.items.filter { $0.status(on: store.today) == view }.count)")
                    .font(.system(size: 12)).monospacedDigit()
            }
            .foregroundStyle(currentStatus == view ? Color.primary : Color.secondary)
            .padding(.horizontal, 8).frame(height: 30)
            .background(Color.primary.opacity(currentStatus == view ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("status.\(view.rawValue)")
    }

    private func sidebarListLabel(_ title: String, color: Color, symbol: String, count: Int, selected: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white).frame(width: 24, height: 24)
                .background(color, in: Circle())
            Text(title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 2)
            Text("\(count)").font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4).frame(height: 36)
        .background(Color.primary.opacity(selected ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var detail: some View {
        if !store.permissionGranted { permissionView }
        else {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                if let message = errorMessage ?? store.errorMessage { errorBanner(message).padding(.horizontal, 16) }
                if visibleItems.isEmpty && !showsComposer {
                    emptyView.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { reminderList }
                if let undo = undoCompletion { completionFeedback(undo).padding(12) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(currentStatus.title).font(.system(size: 32, weight: .bold))
                    .foregroundStyle(statusColor(currentStatus))
                if let selectedList {
                    Text(selectedList.title).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Menu {
                Picker("显示方式", selection: $grouped) {
                    Text("平铺").tag(false)
                    Text("按列表分组").tag(true)
                }
            } label: {
                Image(systemName: grouped ? "rectangle.3.group" : "ellipsis.circle")
                    .font(.system(size: 16)).foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("显示方式").accessibilityIdentifier("view.grouping")
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
            Text(message).font(.callout).textSelection(.enabled)
            Spacer()
            Button {
                errorMessage = nil
                store.errorMessage = nil
            } label: { Image(systemName: "xmark") }
            .buttonStyle(.plain).accessibilityLabel("关闭错误提示")
        }
        .padding(.vertical, 12)
    }

    private var quickComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "circle").font(.system(size: 18, weight: .light)).foregroundStyle(.tertiary)
                TextField("要做什么？", text: $quickTitle)
                    .textFieldStyle(.plain).font(.system(size: 14))
                    .focused($quickFocused).onSubmit(saveQuickItem).disabled(quickSaving)
                    .accessibilityIdentifier("quick.title")
                    .onExitCommand {
                        if showSchedule { showSchedule = false }
                        else { showQuickEntry = false; quickFocused = false }
                    }
                Button { showQuickEntry = false; quickFocused = false } label: { Image(systemName: "xmark") }
                    .font(.system(size: 10, weight: .medium)).buttonStyle(.plain)
                    .foregroundStyle(.tertiary).help("收起录入，保留草稿")
            }
            HStack(spacing: 12) {
                Button { showSchedule = true } label: {
                    Label(quickDateLabel, systemImage: quickKind == .range ? "calendar.badge.clock" : "calendar")
                        .font(.system(size: 11)).lineLimit(1)
                }
                .buttonStyle(.borderless).help(quickDateLabel)
                .frame(maxWidth: 200, alignment: .leading).accessibilityIdentifier("quick.date")
                .popover(isPresented: $showSchedule, arrowEdge: .bottom) {
                    VStack(spacing: 0) {
                        ReminderSchedulePicker(kind: $quickKind, startDate: $quickStart, dueDate: $quickDue, today: store.today)
                        HStack {
                            Spacer()
                            Button("完成") { showSchedule = false; quickFocused = true }
                                .keyboardShortcut(.cancelAction).controlSize(.small)
                                .accessibilityIdentifier("quick.scheduleDone")
                        }.padding(.horizontal, 18).padding(.bottom, 14)
                    }
                }
                Menu {
                    ForEach(store.lists) { list in
                        Button { quickListID = list.id } label: {
                            Text(listName(list.id))
                            if newList?.id == list.id { Image(systemName: "checkmark") }
                        }.disabled(!list.isWritable)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle().fill(reminderColor(newList?.colorHex ?? "#808080")).frame(width: 5, height: 5)
                        Text(newList?.title ?? "选择列表").lineLimit(1)
                    }.font(.system(size: 11))
                }
                .menuStyle(.borderlessButton).frame(maxWidth: 130, alignment: .leading)
                .help(newList?.displayTitle ?? "选择列表").accessibilityIdentifier("quick.list")
                Button(action: openQuickDetails) { Image(systemName: "text.alignleft") }
                    .buttonStyle(.borderless).help("添加备注和详情").accessibilityIdentifier("quick.details")
                Spacer(minLength: 4)
                if quickSaving { ProgressView().controlSize(.small) }
                Button("添加", action: saveQuickItem).buttonStyle(.borderedProminent).controlSize(.small)
                    .disabled(!canQuickSave).accessibilityIdentifier("quick.save")
            }
            .padding(.leading, 28).foregroundStyle(.secondary)
            if let quickError { Text(quickError).font(.caption).foregroundStyle(.red) }
            if quickKind == .range && Day(quickStart) > Day(quickDue) {
                Text("截止日期不能早于开始日期").font(.caption).foregroundStyle(.red)
            }
            if newList?.isWritable != true {
                Text("请选择可编辑的列表，草稿会为你保留。").font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(quickSaving)
        .padding(.horizontal, 4).padding(.vertical, 10)
        .onAppear { quickFocused = true }
        .id("quick-composer")
    }

    private var quickDateLabel: String {
        if quickKind == .unscheduled { return "未安排日期" }
        if quickKind == .range {
            return "\(shortReminderDay(Day(quickStart), relativeTo: store.today)) → \(shortReminderDay(Day(quickDue), relativeTo: store.today))"
        }
        return shortReminderDay(Day(quickDue), relativeTo: store.today)
    }

    private var reminderList: some View {
        ScrollViewReader { proxy in
        List(selection: $selectedItemID) {
            ForEach(displayRows) { entry in
                switch entry {
                case let .heading(key, title, _):
                    VStack(alignment: .leading, spacing: 7) {
                        Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 1)
                        HStack {
                            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                            Spacer()
                            Button { beginQuick(kind: key.contains("single") ? .single : .range) } label: {
                                Image(systemName: "plus").font(.system(size: 11))
                            }.buttonStyle(.plain).foregroundStyle(.secondary)
                                .help("添加区间事项").accessibilityIdentifier("section.addRange")
                        }
                    }
                    .padding(.top, 8).padding(.bottom, 4)
                    .selectionDisabled().listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                case let .group(id, title, color, count):
                    Button {
                        if collapsedGroups.contains(id) { collapsedGroups.remove(id) }
                        else { collapsedGroups.insert(id) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: collapsedGroups.contains(id) ? "chevron.right" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold)).frame(width: 12)
                            Circle().fill(reminderColor(color)).frame(width: 6, height: 6)
                            Text(title).font(.system(size: 12, weight: .medium))
                            Text("\(count)").font(.system(size: 11)).foregroundStyle(.tertiary)
                            Spacer()
                        }
                        .foregroundStyle(.secondary).padding(.vertical, 9).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).selectionDisabled()
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .accessibilityLabel("\(collapsedGroups.contains(id) ? "展开" : "折叠") \(title)，\(count) 项")
                case let .item(item, showsList):
                    ReminderRow(item: item, list: store.lists.first { $0.id == item.calendarID },
                                today: store.today, showsList: showsList,
                                isBusy: busyIDs.contains(item.id), isSelected: selectedItemID == item.id,
                                select: { selectItem(item) },
                                complete: { toggleCompletion(item) },
                                edit: { editItem(item) },
                                delete: { pendingDelete = item })
                        .tag(item.id)
                        .selectionDisabled()
                        .id(item.id)
                        .contextMenu {
                            Button("编辑详情…") { editItem(item) }
                            Button(item.isCompleted ? "恢复未完成" : "标记完成") { toggleCompletion(item) }
                                .disabled(!isWritable(item))
                            Divider()
                            Button("删除…", role: .destructive) { pendingDelete = item }
                                .disabled(!isWritable(item))
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
            }
            if showsComposer {
                quickComposer
                    .selectionDisabled().listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0))
            } else if offersQuickEntry && query.isEmpty {
                Button(action: beginNewItem) {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").frame(width: 22)
                        Text(quickHasDraft ? "继续编辑草稿" : "添加事项")
                        Spacer()
                        Text("⌘N").font(.system(size: 10)).foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 14).contentShape(Rectangle())
                }.buttonStyle(.plain).selectionDisabled().listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.plain)
        // Recreate native rows when navigation changes their metadata and intrinsic height.
        .id("\(currentStatus.rawValue):\(selectedListID):\(grouped)")
        .scrollContentBackground(.hidden)
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 24)
        .focusable()
        .focusEffectDisabled()
        .focused($listFocused)
        .onKeyPress(phases: .down, action: handleListKey)
        .onDeleteCommand {
            if let item = selectedItem, isWritable(item) { pendingDelete = item }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: visibleItems.map(\.id))
        .accessibilityIdentifier("reminder.items")
        .accessibilityHint("上下方向键选择事项，回车编辑，空格完成。")
        .onChange(of: selectedItemID) { _, id in
            if let id { proxy.scrollTo(id) }
        }
        .onChange(of: showQuickEntry) { _, show in
            if show { proxy.scrollTo("quick-composer", anchor: .bottom) }
        }
        }
    }

    private var displayRows: [ReminderDisplayRow] {
        var result: [ReminderDisplayRow] = []
        let buckets: [(String, String, [ReminderItem])] = currentStatus == .focus
            ? [("single", "今天", visibleItems.filter { $0.kind == .single }),
               ("range", "进行中", visibleItems.filter { $0.kind == .range })]
            : [(currentStatus.rawValue, "", visibleItems)]
        for (key, title, items) in buckets where !items.isEmpty {
            if !title.isEmpty && key != "single" { result.append(.heading("heading:\(key)", title, items.count)) }
            let listIDs = items.reduce(into: [String]()) { ids, item in
                if !ids.contains(item.calendarID) { ids.append(item.calendarID) }
            }
            if grouped && listIDs.count > 1 {
                for listID in listIDs {
                    let id = "group:\(key):\(listID)"
                    let groupItems = items.filter { $0.calendarID == listID }
                    let list = store.lists.first { $0.id == listID }
                    result.append(.group(id, listName(listID), list?.colorHex ?? "#808080", groupItems.count))
                    if !collapsedGroups.contains(id) {
                        result += groupItems.map { .item($0, false) }
                    }
                }
            } else {
                result += items.map { .item($0, selectedListID.isEmpty) }
            }
        }
        return result
    }

    @ViewBuilder private var emptyView: some View {
        if !query.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 28, weight: .light)).foregroundStyle(.tertiary)
                Text("没有找到匹配的事项").font(.system(size: 18, weight: .medium))
                Text("搜索仅在当前状态和列表范围内进行。").font(.callout).foregroundStyle(.secondary)
                Button("清除搜索") { searchText = "" }.buttonStyle(.bordered)
            }
        } else if let selectedList, scopedItems.isEmpty, !stateItems.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 28, weight: .light)).foregroundStyle(.tertiary)
                Text("当前列表没有匹配的事项")
                    .font(.system(size: 18, weight: .medium))
                Text("“\(selectedList.title)”中没有\(currentStatus.title)的事项。其他列表还有 \(stateItems.count) 项。")
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                Button("查看所有列表") { selectedListID = "" }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("empty.clearFilter")
            }
        } else {
            VStack(spacing: 12) {
                Text(emptyTitle).font(.system(size: 20, weight: .semibold)).foregroundStyle(.secondary)
                Text(emptyDescription).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                if currentStatus == .focus || currentStatus == .future || currentStatus == .unscheduled {
                    HStack(spacing: 10) {
                        Button(quickHasDraft ? "继续编辑草稿" : currentStatus == .future ? "安排明天" : currentStatus == .unscheduled ? "记下一件事" : "今天要做") {
                            beginNewItem()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("安排区间") { beginQuick(kind: .range) }
                            .buttonStyle(.bordered)
                    }
                    .padding(.top, 6)
                } else if currentStatus == .needsReview {
                    Button("查看未安排事项") { status = .unscheduled }.buttonStyle(.bordered)
                } else {
                    Button("返回要关注") { status = .focus }.buttonStyle(.bordered)
                }
            }
            .padding(.bottom, showsComposer ? 16 : 42)
        }
    }

    private var emptyTitle: String {
        switch currentStatus {
        case .focus: return "没有需要关注的事项"
        case .future: return "还没有未来的安排"
        case .overdue: return "没有过期事项"
        case .completed: return "完成的事项会留在这里"
        case .unscheduled: return "没有未安排的事项"
        case .needsReview: return "日期都很清楚"
        }
    }
    private var emptyDescription: String {
        switch currentStatus {
        case .focus: return "安排今天要做的事，或给自己一段完成的时间。"
        case .future: return "选定一天，或给自己一段完成的时间。"
        case .overdue: return "错过截止日期的事项会保留在这里，不会被自动完成或删除。"
        case .completed: return "每件完成的事都会被保留；需要时也能恢复为未完成。"
        case .unscheduled: return "暂时不设日期，不会出现在要关注的列表中。"
        case .needsReview: return "开始日期晚于截止日期等需要检查的事项会出现在这里。"
        }
    }

    private var permissionView: some View {
        ContentUnavailableView {
            Label("连接系统提醒事项", systemImage: "checklist")
        } description: {
            Text(store.authorizationDenied
                 ? "请在系统设置的“隐私与安全性 → 提醒事项”中允许访问，然后返回刷新。"
                 : "你的事项留在系统中。这里帮你看清现在要做什么。")
        } actions: {
            if store.authorizationDenied {
                Button("打开系统设置") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                }
                Button("重新检查") { Task { await store.refresh() } }
            } else {
                Button("允许访问提醒事项") { Task { await store.requestAccess() } }
                    .buttonStyle(.borderedProminent).disabled(store.isLoading)
                    .accessibilityIdentifier("permission.request")
            }
            if let message = store.errorMessage { Text(message).foregroundStyle(.red) }
        }
    }

    private func completionFeedback(_ undo: CompletionUndo) -> some View {
        HStack(spacing: 8) {
            Image(systemName: undo.previous ? "arrow.uturn.backward" : "checkmark.circle")
                .foregroundStyle(.secondary)
            Text(undo.previous ? "已恢复“\(undo.item.title)”" : "已完成“\(undo.item.title)”")
                .font(.callout).lineLimit(1)
            Spacer(minLength: 4)
            Button("撤销", action: undoLastCompletion)
                .buttonStyle(.borderless).disabled(busyIDs.contains(undo.item.id))
                .help("撤销上一次完成操作；列表获得焦点时可按 ⌘Z")
                .accessibilityIdentifier("completion.undo")
            Button { undoCompletion = nil } label: { Image(systemName: "xmark").font(.caption) }
                .buttonStyle(.plain).accessibilityLabel("关闭完成提示")
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .padding(.top, 8)
    }

    private var selectedItem: ReminderItem? {
        visibleItems.first { $0.id == selectedItemID }
    }

    private func handleListKey(_ press: KeyPress) -> KeyPress.Result {
        // This handler belongs to List, so text fields retain their editing shortcuts.
        if press.modifiers.contains(.command), press.characters.lowercased() == "z", undoCompletion != nil {
            undoLastCompletion()
            return .handled
        }
        guard press.modifiers.intersection([.command, .option, .control]).isEmpty else { return .ignored }
        if press.key == .upArrow || press.key == .downArrow {
            let rows = displayRows.compactMap { entry -> ReminderItem? in
                if case let .item(item, _) = entry { return item }
                return nil
            }
            guard !rows.isEmpty else { return .ignored }
            let index = rows.firstIndex { $0.id == selectedItemID }
            let next: Int
            if press.key == .downArrow { next = min((index ?? -1) + 1, rows.count - 1) }
            else { next = max((index ?? rows.count) - 1, 0) }
            selectItem(rows[next])
            return .handled
        }
        guard let item = selectedItem else { return .ignored }
        if press.key == .return { editItem(item); return .handled }
        if press.key == .space, isWritable(item) { toggleCompletion(item); return .handled }
        return .ignored
    }

    private func listName(_ id: String) -> String {
        guard let list = store.lists.first(where: { $0.id == id }) else { return "其他列表" }
        return store.lists.filter { $0.title == list.title }.count > 1 ? list.displayTitle : list.title
    }

    private func isWritable(_ item: ReminderItem) -> Bool {
        store.lists.first { $0.id == item.calendarID }?.isWritable == true
    }

    private func beginNewItem() {
        guard !quickSaving else { return }
        if offersQuickEntry { beginQuick(kind: quickHasDraft ? quickKind : newKind) }
        else { presentNew(kind: .single) }
    }

    private func beginQuick(kind: ScheduleKind) {
        guard !quickSaving else { return }
        searchText = ""
        if !quickHasDraft {
            quickKind = kind
            quickStart = newDay.date
            quickDue = kind == .range ? Calendar(identifier: .gregorian).date(byAdding: .day, value: 2, to: newDay.date)! : newDay.date
            quickListID = newListID ?? ""
        } else { quickKind = kind }
        quickHasDraft = true
        showQuickEntry = true
        quickFocused = true
        selectedItemID = nil
    }

    private func presentNew(kind: ScheduleKind) {
        editor = ReminderEditTarget(item: nil, listID: newListID, title: "", kind: kind, day: newDay)
    }

    private func openQuickDetails() {
        guard !quickSaving else { return }
        editor = ReminderEditTarget(item: nil, listID: newList?.id, title: quickTitle,
                                    kind: quickKind, day: Day(quickDue), start: Day(quickStart), due: Day(quickDue), usesQuickDraft: true)
    }

    private func selectItem(_ item: ReminderItem) {
        guard editor == nil else { return }
        selectedItemID = item.id
        quickFocused = false
        listFocused = true
    }

    private func editItem(_ item: ReminderItem) {
        guard !busyIDs.contains(item.id) else { return }
        editor = ReminderEditTarget(item: item, listID: item.calendarID)
    }

    private func saveQuickItem() {
        guard canQuickSave, let list = newList else {
            if !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && newList?.isWritable != true {
                quickError = "请先选择一个可编辑的列表，草稿会为你保留。"
            }
            return
        }
        let title = quickTitle
        let kind = quickKind
        let start = Day(quickStart)
        let due = Day(quickDue)
        let state = currentStatus
        let scope = selectedListID
        quickSaving = true
        quickError = nil
        Task {
            do {
                try await store.save(original: nil, title: title, notes: "", calendarID: list.id,
                                     kind: kind, start: start, due: due)
                quickTitle = ""
                quickHasDraft = false
                if currentStatus == state && selectedListID == scope { quickFocused = true }
            } catch { quickError = error.localizedDescription }
            quickSaving = false
        }
    }

    private func toggleCompletion(_ item: ReminderItem) {
        guard !busyIDs.contains(item.id), isWritable(item) else { return }
        let state = currentStatus
        let wasSelected = selectedItemID == item.id
        let index = visibleItems.firstIndex { $0.id == item.id }
        let nextID = index.flatMap { position in
            position + 1 < visibleItems.count ? visibleItems[position + 1].id :
                position > 0 ? visibleItems[position - 1].id : nil
        }
        busyIDs.insert(item.id)
        errorMessage = nil
        Task {
            do {
                try await store.setCompleted(item, completed: !item.isCompleted)
                undoCompletion = CompletionUndo(item: item, previous: item.isCompleted)
                if wasSelected && currentStatus == state { selectedItemID = nextID }
            } catch { errorMessage = error.localizedDescription }
            busyIDs.remove(item.id)
        }
    }

    private func undoLastCompletion() {
        guard let undo = undoCompletion, !busyIDs.contains(undo.item.id) else { return }
        busyIDs.insert(undo.item.id)
        Task {
            do {
                let latest = store.items.first { $0.id == undo.item.id } ?? undo.item
                try await store.setCompleted(latest, completed: undo.previous)
                undoCompletion = nil
                selectedItemID = latest.id
            } catch { errorMessage = error.localizedDescription }
            busyIDs.remove(undo.item.id)
        }
    }

    private func deleteReminder(_ item: ReminderItem) {
        pendingDelete = nil
        busyIDs.insert(item.id)
        errorMessage = nil
        Task {
            do {
                try await store.delete(item)
                if undoCompletion?.item.id == item.id { undoCompletion = nil }
                if selectedItemID == item.id { selectedItemID = nil }
            } catch { errorMessage = error.localizedDescription }
            busyIDs.remove(item.id)
        }
    }
}

private struct ReminderEditTarget: Identifiable {
    let id = UUID()
    var item: ReminderItem?
    var listID: String?
    var title = ""
    var kind: ScheduleKind?
    var day: Day?
    var start: Day?
    var due: Day?
    var usesQuickDraft = false
}

private struct CompletionUndo {
    let item: ReminderItem
    let previous: Bool
}

private enum ReminderDisplayRow: Identifiable {
    case heading(String, String, Int)
    case group(String, String, String, Int)
    case item(ReminderItem, Bool)

    var id: String {
        switch self {
        case let .heading(id, _, _), let .group(id, _, _, _): return id
        case let .item(item, _): return item.id
        }
    }
}

func deadlineText(_ item: ReminderItem, today: Day) -> String? {
    if item.isCompleted { return nil }
    let calendar = Calendar(identifier: .gregorian)
    if item.status(on: today) == .future {
        let start = item.start ?? item.due
        return start.map { "\(shortReminderDay($0, relativeTo: today))开始" }
    }
    guard let due = item.due else { return nil }
    if item.status(on: today) == .needsReview { return "检查日期" }
    if due == today { return "今天截止" }
    let distance = calendar.dateComponents([.day], from: today.date, to: due.date).day ?? 0
    if distance < 0 { return "已过期 \(-distance) 天" }
    if distance == 1 { return "明天截止" }
    return "还有 \(distance) 天"
}

func deadlineColor(_ item: ReminderItem, today: Day) -> Color {
    if item.status(on: today) == .overdue || item.status(on: today) == .needsReview { return .red }
    if item.due == today { return .orange }
    return .secondary
}

func shortReminderDay(_ day: Day, relativeTo today: Day, usesRelativeDate: Bool = true) -> String {
    if usesRelativeDate {
        if day == today { return "今天" }
        let calendar = Calendar(identifier: .gregorian)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today.date), day == Day(tomorrow) { return "明天" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today.date), day == Day(yesterday) { return "昨天" }
    }
    return day.year == today.year ? "\(day.month) 月 \(day.day) 日" : "\(day.year) 年 \(day.month) 月 \(day.day) 日"
}

func reminderDateText(_ item: ReminderItem, today: Day = Day(Date())) -> String {
    if let start = item.start, let due = item.due {
        return start == due ? shortReminderDay(due, relativeTo: today) :
            "\(shortReminderDay(start, relativeTo: today)) — \(shortReminderDay(due, relativeTo: today))"
    }
    if let due = item.due { return shortReminderDay(due, relativeTo: today) }
    if let start = item.start { return "\(shortReminderDay(start, relativeTo: today)) 开始 · 未设截止" }
    return "未安排日期"
}

struct FocusMenuView: View {
    @EnvironmentObject private var store: ReminderStore
    var openMain: () -> Void
    @UIState private var busyIDs: Set<String> = []
    @UIState private var errorMessage: String?
    @UIState private var undoCompletion: CompletionUndo?

    private var items: [ReminderItem] {
        ReminderRules.sorted(store.items.filter { $0.status(on: store.today) == .focus }, status: .focus)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("要关注").font(.system(size: 17, weight: .semibold))
                Text("\(items.count)").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Text(shortReminderDay(store.today, relativeTo: store.today, usesRelativeDate: false))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if !store.permissionGranted {
                Text("打开主窗口以连接系统提醒事项。").font(.callout).foregroundStyle(.secondary)
            } else if items.isEmpty {
                Text("当前没有需要关注的事项。").font(.callout).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(items.prefix(8))) { item in menuRow(item) }
                if items.count > 8 {
                    Text("还有 \(items.count - 8) 项").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let message = errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
            if let undo = undoCompletion {
                HStack(spacing: 8) {
                    Text("已完成“\(undo.item.title)”").font(.caption).lineLimit(1)
                    Spacer(minLength: 0)
                    Button("撤销") { undoLastCompletion() }
                        .buttonStyle(.borderless).disabled(busyIDs.contains(undo.item.id))
                        .accessibilityIdentifier("menu.completion.undo")
                }
            }
            Divider()
            HStack {
                Button("打开主窗口", action: openMain).buttonStyle(.bordered)
                Spacer()
                Button("退出") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
        }
        .padding(16).frame(width: 340)
    }

    private func menuRow(_ item: ReminderItem) -> some View {
        HStack(spacing: 10) {
            Button { complete(item) } label: {
                if busyIDs.contains(item.id) {
                    ProgressView().controlSize(.small).frame(width: 16, height: 16)
                } else {
                    Image(systemName: "circle").font(.system(size: 16, weight: .light))
                }
            }
            .buttonStyle(.plain)
            .disabled(busyIDs.contains(item.id) || store.lists.first(where: { $0.id == item.calendarID })?.isWritable != true)
            .accessibilityLabel("完成：\(item.title)")
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.system(size: 13)).lineLimit(2)
                Text(item.kind == .single ? "今天要做" : reminderDateText(item, today: store.today))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let deadline = deadlineText(item, today: store.today) {
                Text(deadline).font(.system(size: 11)).foregroundStyle(deadlineColor(item, today: store.today))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func complete(_ item: ReminderItem) {
        guard !busyIDs.contains(item.id) else { return }
        busyIDs.insert(item.id)
        Task {
            do {
                try await store.setCompleted(item, completed: true)
                undoCompletion = CompletionUndo(item: item, previous: false)
            } catch { errorMessage = error.localizedDescription }
            busyIDs.remove(item.id)
        }
    }

    private func undoLastCompletion() {
        guard let undo = undoCompletion, !busyIDs.contains(undo.item.id) else { return }
        busyIDs.insert(undo.item.id)
        Task {
            do {
                let latest = store.items.first { $0.id == undo.item.id } ?? undo.item
                try await store.setCompleted(latest, completed: undo.previous)
                undoCompletion = nil
            } catch { errorMessage = error.localizedDescription }
            busyIDs.remove(undo.item.id)
        }
    }
}
