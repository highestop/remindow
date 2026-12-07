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
    @UIState private var pendingDelete: ReminderItem?
    @UIState private var busyIDs: Set<String> = []
    @UIState private var errorMessage: String?
    @UIState private var undoCompletion: CompletionUndo?
    @UIState private var collapsedGroups: Set<String> = []
    @UIState private var quickTitle = ""
    @UIState private var quickError: String?
    @UIState private var quickSaving = false
    @UIState private var showQuickEntry = false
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
    private var newList: ReminderList? { store.lists.first { $0.id == newListID } }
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
        query.isEmpty && offersQuickEntry && (showQuickEntry || !visibleItems.isEmpty)
    }
    private var canQuickSave: Bool {
        !quickSaving && !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        newList?.isWritable == true
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 270)
        } detail: {
            detail
        }
        .frame(minWidth: 820, minHeight: 560)
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索当前视图")
        .toolbar {
            ToolbarItemGroup {
                if store.isLoading {
                    ProgressView().controlSize(.small).help("正在读取系统提醒事项")
                }
                Menu {
                    Toggle("按列表分组", isOn: $grouped)
                        .accessibilityIdentifier("view.grouping")
                    Divider()
                    Button("刷新系统数据") { Task { await store.refresh() } }
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(store.isLoading)
                    Button("管理列表…") { showListManager = true }
                } label: {
                    Label("显示方式", systemImage: grouped ? "rectangle.3.group" : "line.3.horizontal.decrease")
                }
                .help(grouped ? "按列表分组；同组事项按日期排序" : "平铺；按全局优先顺序排列")
                .disabled(!store.permissionGranted)
                .accessibilityIdentifier("view.options")
                Button(action: beginNewItem) {
                    Label("新建事项", systemImage: "plus")
                }
                .labelStyle(.titleAndIcon)
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!store.permissionGranted)
                .accessibilityIdentifier("reminder.new")
            }
        }
        .sheet(item: $editor, onDismiss: { if showQuickEntry { quickFocused = true } }) { target in
            ReminderEditor(original: target.item, initialListID: target.listID,
                           initialTitle: target.title, initialKind: target.kind, initialDay: target.day,
                           onSave: {
                if target.usesQuickDraft && quickTitle == target.title {
                    quickTitle = ""
                    quickError = nil
                }
            })
            .environmentObject(store)
        }
        .sheet(isPresented: $showListManager) {
            ListManagerView().environmentObject(store)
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
        .onChange(of: selectedItemID) { _, itemID in
            guard itemID != nil, editor == nil else { return }
            quickFocused = false
            listFocused = true
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $status) {
                Section("全部事项") {
                    ForEach([TaskStatus.focus, .future, .overdue, .completed]) { view in
                        statusRow(view).tag(view)
                    }
                }
                Section("其他") {
                    statusRow(.unscheduled).tag(TaskStatus.unscheduled)
                    statusRow(.needsReview).tag(TaskStatus.needsReview)
                }
                Section("列表筛选") {
                    scopeRow(id: "", title: "所有列表", colorHex: nil, count: stateItems.count)
                    ForEach(store.lists) { list in
                        scopeRow(id: list.id, title: listName(list.id), colorHex: list.colorHex,
                                 count: stateItems.filter { $0.calendarID == list.id }.count)
                    }
                }
            }
            .listStyle(.sidebar)
            .padding(.top, 10)
            .accessibilityIdentifier("sidebar.navigation")
            HStack {
                Button { showListManager = true } label: {
                    Label("管理列表", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(.borderless)
                .disabled(!store.permissionGranted)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
    }

    private func statusRow(_ view: TaskStatus) -> some View {
        let count = store.items.filter { $0.status(on: store.today) == view }.count
        return HStack(spacing: 9) {
            Image(systemName: view.symbol)
                .font(.system(size: 14))
                .frame(width: 20)
                .foregroundStyle(view == .overdue && count > 0 ? Color.red : Color.secondary)
            Text(view.title).font(.system(size: 13))
            Spacer(minLength: 4)
            if count > 0 {
                Text("\(count)").font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .frame(minHeight: 28)
        .help("\(view.title)：全部列表共 \(count) 项")
        .accessibilityLabel("\(view.title)，全部列表 \(count) 项")
        .accessibilityIdentifier("status.\(view.rawValue)")
    }

    private func scopeRow(id: String, title: String, colorHex: String?, count: Int) -> some View {
        Button {
            selectedListID = id
        } label: {
            HStack(spacing: 9) {
                if let colorHex {
                    Circle().fill(reminderColor(colorHex)).frame(width: 7, height: 7).frame(width: 20)
                } else {
                    Image(systemName: "tray").font(.system(size: 13)).frame(width: 20).foregroundStyle(.secondary)
                }
                Text(title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 2)
                if count > 0 {
                    Text("\(count)").font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                if selectedListID == id {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(minHeight: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .selectionDisabled()
        .help("\(title)：\(currentStatus.title) \(count) 项")
        .accessibilityLabel("筛选 \(title)，\(count) 项")
        .accessibilityValue(selectedListID == id ? "已选择" : "未选择")
        .accessibilityIdentifier(id.isEmpty ? "list.all" : "list.\(id)")
    }

    @ViewBuilder private var detail: some View {
        if !store.permissionGranted {
            permissionView
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                if let message = errorMessage ?? store.errorMessage {
                    errorBanner(message)
                }
                if showsComposer {
                    quickComposer.padding(.top, 22).padding(.bottom, 16)
                        .onAppear { if showQuickEntry { quickFocused = true } }
                }
                if visibleItems.isEmpty {
                    emptyView.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    reminderList
                        .padding(.top, showsComposer ? 0 : 24)
                }
                if let undo = undoCompletion {
                    completionFeedback(undo)
                }
            }
            .padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 12)
            .frame(maxWidth: 780, maxHeight: .infinity, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(shortReminderDay(store.today, relativeTo: store.today, usesRelativeDate: false))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(currentStatus.title).font(.system(size: 28, weight: .semibold))
                Spacer(minLength: 4)
                if let selectedList {
                    Button { selectedListID = "" } label: {
                        HStack(spacing: 6) {
                            Circle().fill(reminderColor(selectedList.colorHex)).frame(width: 6, height: 6)
                            Text(selectedList.title).lineLimit(1)
                            Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        }
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .help("清除列表筛选，显示所有列表")
                    .accessibilityIdentifier("list.clearFilter")
                }
            }
            Text(headerSummary).font(.system(size: 13)).foregroundStyle(.secondary)
        }
    }

    private var headerSummary: String {
        if !query.isEmpty { return "找到 \(visibleItems.count) 项 · 搜索当前视图" }
        if currentStatus == .focus {
            let todayCount = visibleItems.filter { $0.kind == .single }.count
            let rangeCount = visibleItems.count - todayCount
            if visibleItems.isEmpty { return selectedListID.isEmpty ? "今天的注意力，留给现在需要做的事。" : "这个列表当前没有需要关注的事项。" }
            return "\(visibleItems.count) 项需要关注 · 今天 \(todayCount) 项，进行中 \(rangeCount) 项"
        }
        switch currentStatus {
        case .future: return "\(visibleItems.count) 项 · 到开始日期时自动进入关注"
        case .overdue: return "\(visibleItems.count) 项 · 可以完成，或重新安排日期"
        case .completed: return "\(visibleItems.count) 项 · 已完成的事项保留在这里"
        case .unscheduled: return "\(visibleItems.count) 项 · 为事项安排一天或一段时间"
        case .needsReview: return "\(visibleItems.count) 项 · 检查开始和截止日期"
        case .focus: return ""
        }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
                    .frame(width: 20)
                TextField(quickPlaceholder, text: $quickTitle)
                    .textFieldStyle(.plain).font(.system(size: 14))
                    .focused($quickFocused)
                    .onSubmit(saveQuickItem)
                    .disabled(quickSaving)
                    .accessibilityIdentifier("quick.title")
                if quickSaving { ProgressView().controlSize(.small) }
                Button { openQuickDetails() } label: {
                    Label(newKind == .unscheduled ? "安排日期" : shortReminderDay(newDay, relativeTo: store.today),
                          systemImage: "calendar")
                        .font(.system(size: 12))
                        .fixedSize()
                }
                .buttonStyle(.borderless)
                .disabled(quickSaving)
                .help("设置日期、列表和备注")
                .accessibilityLabel("设置日期和事项详情")
                .accessibilityIdentifier("quick.details")
                if !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("添加", action: saveQuickItem)
                        .buttonStyle(.borderedProminent).controlSize(.small)
                        .disabled(!canQuickSave)
                        .accessibilityIdentifier("quick.save")
                }
            }
            .padding(.vertical, 10)
            if quickFocused || !quickTitle.isEmpty || newList?.isWritable != true {
                HStack(spacing: 5) {
                    Text(quickDestination)
                    if newList?.isWritable != true {
                        Button("选择列表…", action: openQuickDetails).buttonStyle(.link)
                    } else {
                        Text("· 回车添加")
                    }
                }
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.leading, 30)
            }
            if let quickError {
                Text(quickError).font(.callout).foregroundStyle(.red).padding(.leading, 30)
            }
            Divider()
        }
    }

    private var quickPlaceholder: String {
        switch currentStatus {
        case .future: return "添加明天开始的事项…"
        case .unscheduled: return "记下一件事，稍后安排…"
        default: return "添加今天要做的事项…"
        }
    }

    private var quickDestination: String {
        guard let newList else { return "请明确选择一个可编辑的提醒列表" }
        guard newList.isWritable else { return "“\(newList.title)”是只读列表" }
        let date = newKind == .unscheduled ? "未安排日期" : shortReminderDay(newDay, relativeTo: store.today)
        return "\(date) · 存入“\(listName(newList.id))”"
    }

    private var reminderList: some View {
        ScrollViewReader { proxy in
        List(selection: $selectedItemID) {
            ForEach(displayRows) { entry in
                switch entry {
                case let .heading(_, title, count):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(title).font(.system(size: 13, weight: .semibold))
                        Text("\(count)").font(.system(size: 11)).foregroundStyle(.tertiary)
                        Spacer()
                    }
                    .padding(.top, 16).padding(.bottom, 8)
                    .selectionDisabled().listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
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
                                isBusy: busyIDs.contains(item.id),
                                select: { selectItem(item) },
                                complete: { toggleCompletion(item) },
                                edit: { editItem(item) },
                                delete: { pendingDelete = item })
                        .tag(item.id)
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
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
        }
    }

    private var displayRows: [ReminderDisplayRow] {
        var result: [ReminderDisplayRow] = []
        let buckets: [(String, String, [ReminderItem])] = currentStatus == .focus
            ? [("single", "今天要做", visibleItems.filter { $0.kind == .single }),
               ("range", "进行中", visibleItems.filter { $0.kind == .range })]
            : [(currentStatus.rawValue, "", visibleItems)]
        for (key, title, items) in buckets where !items.isEmpty {
            if !title.isEmpty { result.append(.heading("heading:\(key)", title, items.count)) }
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
                Image(systemName: emptySymbol).font(.system(size: 30, weight: .light)).foregroundStyle(.tertiary)
                Text(emptyTitle).font(.system(size: 19, weight: .medium))
                Text(emptyDescription).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                if currentStatus == .focus || currentStatus == .future || currentStatus == .unscheduled {
                    HStack(spacing: 10) {
                        Button(currentStatus == .future ? "安排明天" : currentStatus == .unscheduled ? "记下一件事" : "今天要做") {
                            showQuickEntry = true
                            quickFocused = true
                        }
                        .buttonStyle(.borderedProminent)
                        Button("安排一段时间") { presentNew(kind: .range) }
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

    private var emptySymbol: String {
        currentStatus == .focus ? "checkmark.circle" : currentStatus.symbol
    }
    private var emptyTitle: String {
        switch currentStatus {
        case .focus: return "现在可以从容一点"
        case .future: return "还没有未来的安排"
        case .overdue: return "没有过期事项"
        case .completed: return "完成的事项会留在这里"
        case .unscheduled: return "想做的事，都可以先记下来"
        case .needsReview: return "日期都很清楚"
        }
    }
    private var emptyDescription: String {
        switch currentStatus {
        case .focus: return "当前没有需要关注的事项。未来的安排会在开始日出现。"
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
        .padding(.vertical, 10)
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
        if offersQuickEntry {
            searchText = ""
            showQuickEntry = true
            quickFocused = true
        } else { presentNew(kind: .single) }
    }

    private func presentNew(kind: ScheduleKind) {
        editor = ReminderEditTarget(item: nil, listID: newListID, title: "", kind: kind, day: newDay)
    }

    private func openQuickDetails() {
        editor = ReminderEditTarget(item: nil, listID: newListID, title: quickTitle,
                                    kind: newKind, day: newDay, usesQuickDraft: true)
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
        let kind = newKind
        let day = newDay
        let state = currentStatus
        let scope = selectedListID
        quickSaving = true
        quickError = nil
        Task {
            do {
                try await store.save(original: nil, title: title, notes: "", calendarID: list.id,
                                     kind: kind, start: day, due: day)
                quickTitle = ""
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

private struct ReminderRow: View {
    let item: ReminderItem
    let list: ReminderList?
    let today: Day
    let showsList: Bool
    let isBusy: Bool
    let select: () -> Void
    let complete: () -> Void
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Button(action: complete) {
                    if isBusy {
                        ProgressView().controlSize(.small).frame(width: 18, height: 18)
                    } else {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(item.isCompleted ? Color.accentColor : Color.secondary)
                    }
                }
                .buttonStyle(.plain).frame(width: 22, height: 28)
                .disabled(isBusy || list?.isWritable != true)
                .accessibilityLabel(item.isCompleted ? "恢复未完成：\(item.title)" : "完成：\(item.title)")
                .accessibilityIdentifier("complete.\(item.id)")
                Button(action: select) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title.isEmpty ? "未命名事项" : item.title)
                        .font(.system(size: 15, weight: .regular))
                        .strikethrough(item.isCompleted)
                        .foregroundStyle(item.isCompleted ? Color.secondary : Color.primary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if showsList, let list {
                            Circle().fill(reminderColor(list.colorHex)).frame(width: 5, height: 5)
                            Text(list.title).lineLimit(1)
                        }
                        if item.kind == .range {
                            if showsList { Text("·") }
                            Text(reminderDateText(item, today: today)).lineLimit(1)
                        } else if item.status(on: today) != .focus {
                            if showsList { Text("·") }
                            Text(reminderDateText(item, today: today)).lineLimit(1)
                        }
                        if item.hasRecurrence {
                            Image(systemName: "repeat").help("系统重复提醒")
                        }
                        if list?.isWritable != true {
                            Image(systemName: "lock").help("只读列表")
                        }
                    }
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    if !item.notes.isEmpty {
                        Text(item.notes).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture(count: 2).onEnded(edit))
                .accessibilityLabel("选择事项：\(item.title)")
                .accessibilityIdentifier("select.\(item.id)")
                Spacer(minLength: 4)
                if let deadline = deadlineText(item, today: today) {
                    Text(deadline).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(deadlineColor(item, today: today))
                        .lineLimit(1).fixedSize()
                }
                Button(action: edit) { Image(systemName: "info.circle").font(.system(size: 14)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("编辑详情（回车或双击）")
                    .accessibilityLabel("编辑：\(item.title)")
                    .accessibilityIdentifier("edit.\(item.id)")
                    .disabled(isBusy)
                Menu {
                    Button("编辑详情…", action: edit)
                    Button(item.isCompleted ? "恢复未完成" : "标记完成", action: complete)
                        .disabled(list?.isWritable != true)
                    Divider()
                    Button("删除…", role: .destructive, action: delete).disabled(list?.isWritable != true)
                } label: { Image(systemName: "ellipsis").font(.system(size: 13)) }
                .menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize()
                .foregroundStyle(.secondary).disabled(isBusy)
                .accessibilityLabel("\(item.title)的更多操作")
            }
            .frame(minHeight: item.notes.isEmpty ? 60 : 76)
            .contentShape(Rectangle())
            Divider().padding(.leading, 34).opacity(0.55)
        }
        .accessibilityElement(children: .contain)
    }
}

private func deadlineText(_ item: ReminderItem, today: Day) -> String? {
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

private func deadlineColor(_ item: ReminderItem, today: Day) -> Color {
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
