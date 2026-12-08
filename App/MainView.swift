import AppKit
import SwiftUI

// Use the property-wrapper API without depending on the newest SDK macro plugin.
typealias UIState<Value> = SwiftUI.State<Value>

struct MainView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @UIState private var status: TaskStatus = .focus
    @UIState private var selectedDay: Day?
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
    @UIState private var initialSchedule: QuickSchedule?
    @UIState private var quickKind: ScheduleKind = .single
    @UIState private var quickStart = Date()
    @UIState private var quickDue = Date()
    @UIState private var quickListID = ""
    @UIState private var showSchedule = false
    @FocusState private var quickFocused: Bool
    @FocusState private var listFocused: Bool

    private var currentStatus: TaskStatus { status }
    private var agendaDay: Day { selectedDay ?? store.today }
    private var listItems: [ReminderItem] {
        selectedListID.isEmpty ? store.items : store.items.filter { $0.calendarID == selectedListID }
    }
    private var viewTitle: String {
        guard currentStatus == .focus else { return currentStatus.agendaTitle }
        return agendaDay == store.today ? "今日安排" : "\(agendaDay.month) 月 \(agendaDay.day) 日安排"
    }
    private var selectedList: ReminderList? { store.lists.first { $0.id == selectedListID } }
    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var stateItems: [ReminderItem] {
        store.items.filter { $0.status(on: currentStatus == .focus ? agendaDay : store.today) == currentStatus }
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
        if currentStatus == .focus { return agendaDay }
        return currentStatus == .future ? store.today.adding(days: 1) : store.today
    }
    private var offersQuickEntry: Bool {
        [.focus, .future, .unscheduled].contains(currentStatus)
    }
    private var showsComposer: Bool {
        query.isEmpty && showQuickEntry
    }
    private var quickSchedule: QuickSchedule {
        QuickSchedule(kind: quickKind, listID: quickListID,
                      start: quickKind == .range ? Day(quickStart) : nil,
                      due: quickKind == .unscheduled ? nil : Day(quickDue))
    }
    private var quickHasDraft: Bool {
        !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        (initialSchedule.map { $0 != quickSchedule } ?? false)
    }
    private var canQuickSave: Bool {
        !quickSaving && !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        newList?.isWritable == true && (quickKind != .range || Day(quickStart) <= Day(quickDue))
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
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
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索当前视图")
        .sheet(item: $editor, onDismiss: { if showQuickEntry { quickFocused = true } }) { target in
            ReminderEditor(original: target.item, initialListID: target.listID,
                           initialTitle: target.title, initialKind: target.kind, initialDay: target.day,
                           initialStart: target.start, initialDue: target.due,
                           onSave: {
                if target.usesQuickDraft && quickTitle == target.title {
                    quickTitle = ""
                    quickError = nil
                    initialSchedule = quickSchedule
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
        .onChange(of: status) { _, _ in closeEntryOnNavigation() }
        .onChange(of: agendaDay) { _, _ in closeEntryOnNavigation() }
        .onChange(of: selectedListID) { _, _ in closeEntryOnNavigation() }
        .onChange(of: searchText) { _, _ in selectedItemID = nil }
        .onChange(of: selectedItemID) { _, itemID in
            guard itemID != nil, editor == nil else { return }
            quickFocused = false
            listFocused = true
        }
    }

    private var sidebar: some View {
        let stateCounts = stateItems.reduce(into: [String: Int]()) { counts, item in
            counts[item.calendarID, default: 0] += 1
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("浏览").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, 9).padding(.bottom, 4)
                    ForEach([TaskStatus.focus, .future, .unscheduled, .overdue, .completed]) { view in
                        statusButton(view)
                    }
                    if currentStatus == .needsReview || store.items.contains(where: { $0.status(on: store.today) == .needsReview }) {
                        statusButton(.needsReview)
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("列表筛选").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button { showListManager = true } label: {
                            Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 22)
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("管理列表").accessibilityLabel("管理列表")
                    }.padding(.horizontal, 8)
                    Button { selectedListID = "" } label: {
                        sidebarListLabel("所有列表", color: .gray, symbol: "square.stack", count: stateItems.count,
                                         selected: selectedListID.isEmpty)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("list.all")
                    ForEach(store.lists) { list in
                        Button { selectedListID = list.id } label: {
                            sidebarListLabel(listName(list.id), color: reminderColor(list.colorHex), symbol: "circle.fill",
                                             count: stateCounts[list.id, default: 0],
                                             selected: selectedListID == list.id)
                        }
                        .buttonStyle(.plain).help(list.displayTitle)
                        .accessibilityIdentifier("list.filter.\(list.id)")
                        .contextMenu { Button("管理列表…") { showListManager = true } }
                    }
                }
            }
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 16)
        }
        .contentMargins(.top, 0, for: .scrollContent)
        .accessibilityIdentifier("sidebar.navigation")
    }

    private func statusButton(_ view: TaskStatus) -> some View {
        let selected = currentStatus == view
        let reference = view == .focus ? agendaDay : store.today
        let count = listItems.lazy.filter { $0.status(on: reference) == view }.count
        return Button { status = view } label: {
            HStack(spacing: 10) {
                Image(systemName: view.agendaSymbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(view == .overdue && count > 0 ? Color.orange : selected ? agendaTint : Color.secondary)
                Text(view.agendaTitle).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 4)
                if count > 0 {
                    Text(verbatim: String(count)).monospacedDigit().font(.caption.weight(.medium))
                        .foregroundStyle(selected ? agendaTint : Color.secondary)
                }
            }
            .padding(.horizontal, 9).frame(height: 34)
            .background(agendaTint.opacity(selected ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(view.agendaTitle)，\(count) 项")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("status.\(view.rawValue)")
    }

    private func sidebarListLabel(_ title: String, color: Color, symbol: String, count: Int, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: symbol == "circle.fill" ? 8 : 13))
                .foregroundStyle(color).frame(width: 20)
            Text(title).font(.system(size: 12, weight: selected ? .semibold : .regular)).lineLimit(1)
            Spacer(minLength: 3)
            if selected { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(agendaTint) }
        }
        .padding(.horizontal, 9).frame(height: 29)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(count) 项")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var detail: some View {
        if !store.permissionGranted { permissionView }
        else {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                if let message = errorMessage ?? store.errorMessage { errorBanner(message).padding(.horizontal, 16) }
                if visibleItems.isEmpty {
                    emptyView.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { reminderList }
                if let undo = undoCompletion { completionFeedback(undo).padding(.horizontal, 20).padding(.bottom, 8) }
                if offersQuickEntry && query.isEmpty {
                    Divider()
                    captureBar
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    if currentStatus == .focus {
                        Text("\(agendaDay.display) · \(agendaDay.weekdayLabel)")
                            .font(.caption.weight(.medium)).foregroundStyle(agendaTint)
                    }
                    Text(viewTitle).font(.system(size: 29, weight: .bold)).lineLimit(1)
                }
                Spacer(minLength: 2)
                if currentStatus == .focus {
                    HStack(spacing: 7) {
                        Button { selectAgendaDay(agendaDay.adding(days: -7)) } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("上一周").help("上一周").accessibilityIdentifier("agenda.previous")
                        Button("今天") { selectAgendaDay(store.today) }
                            .help("回到今天").accessibilityIdentifier("agenda.today")
                        Button { selectAgendaDay(agendaDay.adding(days: 7)) } label: { Image(systemName: "chevron.right") }
                            .accessibilityLabel("下一周").help("下一周").accessibilityIdentifier("agenda.next")
                    }
                    .controlSize(.small)
                }
                Menu {
                    Picker("显示方式", selection: $grouped) {
                        Text("平铺").tag(false)
                        Text("按列表分组").tag(true)
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("显示方式").help("显示方式").accessibilityIdentifier("view.grouping")
            }
            if currentStatus == .focus {
                AgendaWeek(day: agendaDay, today: store.today, items: listItems, select: selectAgendaDay)
            } else {
                Text("\(selectedList.map { listName($0.id) } ?? "所有列表") · \(visibleItems.count) 项")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 16)
    }

    private var captureBar: some View {
        Group {
            if showsComposer { quickComposer }
            else {
                Button(action: beginNewItem) {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundStyle(agendaTint)
                        Text(quickHasDraft ? "继续编辑草稿" : "添加事项").font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("⌘ N").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 13).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("quick.open")
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 3)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func selectAgendaDay(_ day: Day) {
        selectedDay = day == store.today ? nil : day
    }

    private func closeEntryOnNavigation() {
        selectedItemID = nil
        showSchedule = false
        showQuickEntry = false
        quickFocused = false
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
                        ReminderSchedulePicker(kind: $quickKind, startDate: $quickStart,
                                               dueDate: $quickDue, today: store.today)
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
                case let .heading(_, title, count):
                    HStack(spacing: 7) {
                        Text(title).font(.system(size: 13, weight: .semibold))
                        Text(verbatim: String(count)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 0.5)
                    }
                    .padding(.top, 12).padding(.bottom, 4)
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
        }
        .listStyle(.plain)
        // Recreate native rows when navigation changes their metadata and intrinsic height.
        .id("\(currentStatus.rawValue):\(agendaDay.display):\(selectedListID):\(grouped)")
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 16)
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
        let items = visibleItems
        let buckets: [(String, String, [ReminderItem])]
        switch currentStatus {
        case .focus:
            buckets = [("single", "单日待办", items.filter { $0.kind == .single }),
                       ("range", "跨日事项", items.filter { $0.kind == .range })]
        case .future:
            let byDay = Dictionary(grouping: items) { $0.start ?? $0.due }
            buckets = byDay.keys.compactMap { $0 }.sorted().map { day in
                (day.display, "\(shortReminderDay(day, relativeTo: store.today)) · \(day.weekdayLabel)", byDay[day] ?? [])
            }
        default:
            buckets = [(currentStatus.rawValue, "", items)]
        }
        for (key, title, items) in buckets where !items.isEmpty {
            if !title.isEmpty { result.append(.heading("heading:\(key)", title, items.count)) }
            let listIDs = items.reduce(into: [String]()) { ids, item in
                if !ids.contains(item.calendarID) { ids.append(item.calendarID) }
            }
            if grouped && selectedListID.isEmpty {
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
                Text("“\(selectedList.title)”在此视图下为空。其他列表共有 \(stateItems.count) 项。")
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                Button("查看所有列表") { selectedListID = "" }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("empty.clearFilter")
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: currentStatus.agendaSymbol)
                    .font(.system(size: 26, weight: .regular)).foregroundStyle(agendaTint)
                    .frame(width: 56, height: 56).background(agendaTint.opacity(0.08), in: Circle())
                Text(emptyTitle).font(.system(size: 18, weight: .semibold))
                Text(emptyDescription).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 300)
                if !offersQuickEntry {
                    Button("查看今日安排") { selectAgendaDay(store.today); status = .focus }.buttonStyle(.bordered)
                }
            }
            .padding(.bottom, showsComposer ? 16 : 42)
        }
    }

    private var emptyTitle: String {
        switch currentStatus {
        case .focus: return agendaDay == store.today ? "今天没有待办" : "这一天没有待办"
        case .future: return "还没有未来的安排"
        case .overdue: return "没有过期事项"
        case .completed: return "完成的事项会留在这里"
        case .unscheduled: return "没有未安排的事项"
        case .needsReview: return "日期都很清楚"
        }
    }
    private var emptyDescription: String {
        switch currentStatus {
        case .focus: return "点击下方的「添加事项」，即可安排在这一天。"
        case .future: return "选定一天，或给自己一段完成的时间。"
        case .overdue: return "错过截止日期的事项会保留在这里，不会被自动完成或删除。"
        case .completed: return "需要继续处理时，可以将已完成的事项恢复为未完成。"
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
                .keyboardShortcut(visibleItems.isEmpty && !showsComposer && query.isEmpty && editor == nil
                                  ? KeyboardShortcut("z", modifiers: .command) : nil)
                .help("撤销上一次完成操作（⌘Z）")
                .accessibilityIdentifier("completion.undo")
            Button { undoCompletion = nil } label: { Image(systemName: "xmark").font(.caption) }
                .buttonStyle(.plain).accessibilityLabel("关闭完成提示")
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .padding(.top, 8)
    }

    private var displayedItems: [ReminderItem] {
        displayRows.compactMap { row in
            if case let .item(item, _) = row { return item }
            return nil
        }
    }

    private var selectedItem: ReminderItem? {
        displayedItems.first { $0.id == selectedItemID }
    }

    private func handleListKey(_ press: KeyPress) -> KeyPress.Result {
        // This handler belongs to List, so text fields retain their editing shortcuts.
        if press.modifiers.contains(.command), press.characters.lowercased() == "z", undoCompletion != nil {
            undoLastCompletion()
            return .handled
        }
        guard press.modifiers.intersection([.command, .option, .control]).isEmpty else { return .ignored }
        if press.key == .upArrow || press.key == .downArrow {
            let rows = displayedItems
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
        guard offersQuickEntry else { presentNew(kind: .single); return }
        searchText = ""
        if !quickHasDraft {
            quickKind = newKind
            quickStart = newDay.date
            quickDue = newDay.date
            quickListID = newListID ?? ""
            initialSchedule = quickSchedule
            quickError = nil
        }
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
        quickSaving = true
        quickError = nil
        Task {
            do {
                try await store.save(original: nil, title: title, notes: "", calendarID: list.id,
                                     kind: kind, start: start, due: due)
                quickTitle = ""
                initialSchedule = quickSchedule
                if showsComposer { quickFocused = true }
            } catch { quickError = error.localizedDescription }
            quickSaving = false
        }
    }

    private func toggleCompletion(_ item: ReminderItem) {
        guard !busyIDs.contains(item.id), isWritable(item) else { return }
        let state = currentStatus
        let day = agendaDay
        let scope = selectedListID
        let rows = displayedItems
        let wasSelected = selectedItemID == item.id
        let nextID = rows.firstIndex(where: { $0.id == item.id }).flatMap { position in
            position + 1 < rows.count ? rows[position + 1].id :
                position > 0 ? rows[position - 1].id : nil
        }
        busyIDs.insert(item.id)
        errorMessage = nil
        Task {
            do {
                try await store.setCompleted(item, completed: !item.isCompleted)
                undoCompletion = CompletionUndo(item: item, previous: item.isCompleted)
                if wasSelected, currentStatus == state, agendaDay == day, selectedListID == scope,
                   selectedItemID == nil || selectedItemID == item.id {
                    selectedItemID = displayedItems.first { $0.id == nextID }?.id
                }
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

private extension TaskStatus {
    var agendaTitle: String {
        switch self {
        case .focus: return "日程"
        case .future: return "即将开始"
        default: return title
        }
    }

    var agendaSymbol: String {
        switch self {
        case .focus: return "calendar"
        case .future: return "sunrise"
        case .overdue: return "clock.badge.exclamationmark"
        case .completed: return "checkmark.circle"
        default: return symbol
        }
    }
}

private struct QuickSchedule: Equatable {
    let kind: ScheduleKind
    let listID: String
    let start: Day?
    let due: Day?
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
        let agenda = items
        let visible = agenda.prefix(8)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(shortReminderDay(store.today, relativeTo: store.today, usesRelativeDate: false)) · \(store.today.weekdayLabel)")
                    .font(.caption.weight(.medium)).foregroundStyle(agendaTint)
                HStack(alignment: .firstTextBaseline) {
                    Text("今日安排").font(.system(size: 21, weight: .bold))
                    Spacer()
                    if store.permissionGranted {
                        Text("\(agenda.count) 项").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            if !store.permissionGranted {
                Text("打开主窗口以连接系统提醒事项。").font(.callout).foregroundStyle(.secondary)
            } else if agenda.isEmpty {
                Text("今天没有待办。").font(.callout).foregroundStyle(.secondary).padding(.vertical, 8)
            } else {
                ViewThatFits(in: .vertical) {
                    sections(visible).fixedSize(horizontal: false, vertical: true)
                    ScrollView { sections(visible) }.frame(height: 238)
                }
                .frame(maxHeight: 238, alignment: .top)
                if agenda.count > visible.count {
                    Text("另有 \(agenda.count - visible.count) 项")
                        .font(.caption).foregroundStyle(.secondary)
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
                Button(action: openMain) {
                    Label("打开主窗口", systemImage: "macwindow")
                }
                .controlSize(.small)
                Spacer()
                Button("退出") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
        }
        .padding(16).frame(width: 340)
    }

    private func sections(_ items: ArraySlice<ReminderItem>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            itemSection("单日待办", items: items.filter { $0.kind == .single })
            itemSection("跨日事项", items: items.filter { $0.kind == .range })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func itemSection(_ title: String, items: [ReminderItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(items) { item in menuRow(item) }
            }
        }
    }

    private func menuRow(_ item: ReminderItem) -> some View {
        let list = store.lists.first { $0.id == item.calendarID }
        return HStack(alignment: .top, spacing: 8) {
            Button { complete(item) } label: {
                Group {
                    if busyIDs.contains(item.id) { ProgressView().controlSize(.small) }
                    else { Image(systemName: "square").font(.system(size: 15)).foregroundStyle(.secondary) }
                }
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busyIDs.contains(item.id) || list?.isWritable != true)
            .accessibilityLabel("完成：\(item.title)")
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(2)
                HStack(spacing: 5) {
                    if let list {
                        Circle().fill(reminderColor(list.colorHex)).frame(width: 5, height: 5)
                        Text(list.title).lineLimit(1)
                        if !list.isWritable { Image(systemName: "lock").accessibilityLabel("只读") }
                    }
                    if item.kind == .range, let deadline = deadlineText(item, today: store.today) {
                        if list != nil { Text("·") }
                        Text(deadline).foregroundStyle(deadlineColor(item, today: store.today))
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 3)
            Spacer(minLength: 4)
        }
        .accessibilityElement(children: .contain)
    }

    private func complete(_ item: ReminderItem) {
        guard !busyIDs.contains(item.id) else { return }
        busyIDs.insert(item.id)
        errorMessage = nil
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
        errorMessage = nil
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
