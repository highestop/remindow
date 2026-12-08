import AppKit
import SwiftUI

// Use the property-wrapper API without depending on the newest SDK macro plugin.
typealias UIState<Value> = SwiftUI.State<Value>

struct MainView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @UIState private var lens: FocusLens = .today
    @UIState private var managing = false
    @AppStorage("showsManagementCalendar") private var showsManagementCalendar = false
    @UIState private var managementMonth: Day?
    @UIState private var completionFilter: CompletionFilter = .all
    @UIState private var selectedDay: Day?
    @AppStorage("selectedReminderList") private var selectedListID = ""
    @UIState private var searchText = ""
    @UIState private var selectedItemID: String?
    @UIState private var editor: ReminderEditTarget?
    @UIState private var showListManager = false
    @UIState private var showNewList = false
    @UIState private var editingList: ReminderList?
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

    private var agendaDay: Day { selectedDay ?? store.today }
    private var selectedList: ReminderList? { store.lists.first { $0.id == selectedListID } }
    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var viewTitle: String {
        if managing { return selectedList.map { listName($0.id) } ?? "所有事项" }
        return lens == .today ? shortReminderDay(agendaDay, relativeTo: store.today, usesRelativeDate: false) : lens.title
    }

    private func countLabel(_ count: Int) -> String {
        if managing { return query.isEmpty ? "\(count) 项" : "\(count) 项搜索结果 · 所有日期" }
        return lens == .today ? "\(count) 项当日截止" : "\(count) 项待办"
    }

    private var scopedItems: [ReminderItem] {
        if managing {
            return store.items.filter { item in
                (selectedListID.isEmpty || item.calendarID == selectedListID) && completionFilter.includes(item)
            }
        }
        return store.items.filter { lens.matches($0, on: lens == .today ? agendaDay : store.today) }
    }

    private var visibleItems: [ReminderItem] {
        let items = scopedItems.filter { item in
            query.isEmpty || item.title.localizedStandardContains(query) ||
            item.notes.localizedStandardContains(query) || listName(item.calendarID).localizedStandardContains(query)
        }
        return managing ? ReminderRules.forManagement(items) : ReminderRules.byDeadline(items)
    }

    private var newListID: String? {
        managing && !selectedListID.isEmpty ? selectedListID : store.defaultListID
    }
    private var calendarCreationList: ReminderList? {
        if let selectedList { return selectedList.isWritable ? selectedList : nil }
        return store.lists.first { $0.id == store.defaultListID && $0.isWritable } ?? store.lists.first(where: \.isWritable)
    }
    private var newList: ReminderList? { store.lists.first { $0.id == (quickListID.isEmpty ? newListID : quickListID) } }
    private var newKind: ScheduleKind { managing ? .unscheduled : .single }
    private var newDay: Day {
        if managing { return store.today }
        if lens == .today { return agendaDay }
        return lens == .upcoming ? store.today.adding(days: 1) : store.today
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
                .navigationSplitViewColumnWidth(min: 222, ideal: 238, max: 270)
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
        .sheet(item: $editingList) { list in
            ListEditor(original: list).environmentObject(store)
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
            Text("“\(item.title)”将从系统提醒事项中删除。如果列表使用 iCloud，删除也会同步到其他设备。")
        }
        .onReceive(NotificationCenter.default.publisher(for: .reminderNavigation)) { notification in
            guard editor == nil, editingList == nil, !showNewList, !showListManager, pendingDelete == nil else { return }
            if let choice = notification.object as? FocusLens { showFocus(choice) }
            else { showManagement(listID: "", resetFilter: true) }
        }
        .onChange(of: store.lists) { _, lists in
            if !selectedListID.isEmpty && !lists.contains(where: { $0.id == selectedListID }) {
                selectedListID = ""
            }
        }
        .onChange(of: lens) { _, _ in closeEntryOnNavigation() }
        .onChange(of: managing) { _, _ in closeEntryOnNavigation() }
        .onChange(of: completionFilter) { _, _ in selectedItemID = nil }
        .onChange(of: showsManagementCalendar) { _, _ in closeEntryOnNavigation() }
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                modeButton("关注", symbol: "scope", active: !managing, id: "mode.focus") {
                    showFocus(lens)
                }
                modeButton("管理", symbol: "square.stack.3d.up", active: managing, id: "mode.manage") {
                    if !managing { showManagement(listID: "") }
                }
            }
            .padding(3)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .padding(.horizontal, 13).padding(.vertical, 10)

            ScrollView {
                if managing { managementNavigation }
                else {
                    VStack(alignment: .leading, spacing: 15) {
                        VStack(spacing: 3) {
                            ForEach(FocusLens.allCases) { choice in
                                let day = choice == .today && lens == .today ? agendaDay : store.today
                                let count = store.items.lazy.filter { choice.matches($0, on: day) }.count
                                Button { showFocus(choice) } label: {
                                    navigationLabel(choice.title, symbol: choice.symbol, color: agendaTint,
                                                    count: count, selected: choice == lens)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(choice.title)，\(count) 项")
                                .accessibilityAddTraits(choice == lens ? .isSelected : [])
                                .accessibilityIdentifier("focus.\(choice.rawValue)")
                                .help("\(choice.title)（⌘\(String(choice.shortcut))）")
                            }
                        }
                        Divider()
                        FocusMonthCalendar(selected: agendaDay, today: store.today, items: store.items, select: selectAgendaDay)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 10)
                }
            }
        }
    }

    private func modeButton(_ title: String, symbol: String, active: Bool, id: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity).frame(height: 29)
                .background {
                    if active { RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .controlBackgroundColor)) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var managementNavigation: some View {
        let counts = Dictionary(grouping: store.items, by: \.calendarID).mapValues(\.count)
        return VStack(alignment: .leading, spacing: 4) {
            Button { showManagement(listID: "") } label: {
                navigationLabel("所有事项", symbol: "tray.full", color: agendaTint, count: store.items.count,
                                selected: selectedListID.isEmpty)
            }
            .buttonStyle(.plain).accessibilityIdentifier("manage.all")

            HStack {
                Text("我的列表").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button { showNewList = true } label: { Image(systemName: "plus") }
                    .help("新建列表").accessibilityLabel("新建列表").accessibilityIdentifier("list.new")
                Button { showListManager = true } label: { Image(systemName: "ellipsis.circle") }
                    .help("管理列表").accessibilityLabel("管理列表").accessibilityIdentifier("list.manage")
            }
            .buttonStyle(.borderless).disabled(!store.permissionGranted)
            .padding(.horizontal, 8).padding(.top, 17).padding(.bottom, 4)
            ForEach(store.lists) { list in
                Button { showManagement(listID: list.id) } label: {
                    navigationLabel(listName(list.id), symbol: "circle.fill", color: reminderColor(list.colorHex),
                                    count: counts[list.id, default: 0], selected: selectedListID == list.id)
                }
                .buttonStyle(.plain).help(list.displayTitle)
                .accessibilityIdentifier("manage.list.\(list.id)")
                .contextMenu {
                    Button("编辑列表…") { editingList = list }.disabled(!list.isWritable || list.isImmutable)
                    Button("管理列表…") { showListManager = true }
                }
            }
        }
        .padding(.horizontal, 13).padding(.top, 8)
    }

    private func navigationLabel(_ title: String, symbol: String, color: Color, count: Int, selected: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: symbol == "circle.fill" ? 8 : 15, weight: .medium))
                .foregroundStyle(symbol == "circle.fill" || selected ? color : .secondary)
                .frame(width: 20)
            Text(title).font(.system(size: 13, weight: selected ? .semibold : .regular)).lineLimit(1)
            Spacer(minLength: 2)
            Text(verbatim: String(count)).monospacedDigit().font(.caption)
                .foregroundStyle(selected ? agendaTint : .secondary)
        }
        .padding(.horizontal, 9).frame(height: 34)
        .background(agendaTint.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }

    private func showFocus(_ choice: FocusLens) {
        navigating {
            managing = false
            lens = choice
            selectedDay = nil
        }
    }

    private func showManagement(listID: String, resetFilter: Bool = false) {
        navigating {
            if !managing || resetFilter { completionFilter = .all }
            managing = true
            selectedListID = listID
        }
    }

    private func navigating(_ change: () -> Void) {
        searchText = ""
        closeEntryOnNavigation()
        change()
    }

    @ViewBuilder private var detail: some View {
        if !store.permissionGranted { permissionView }
        else {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                if let message = errorMessage ?? store.errorMessage { errorBanner(message).padding(.horizontal, 16) }
                if managing && showsManagementCalendar && query.isEmpty {
                    ManagementMonthCalendar(items: visibleItems, lists: store.lists, today: store.today,
                                            canCreate: calendarCreationList != nil, browsedMonth: $managementMonth,
                                            edit: editItem, create: createOnDay)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                } else if visibleItems.isEmpty {
                    emptyView.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { reminderList }
                if let undo = undoCompletion { completionFeedback(undo).padding(.horizontal, 20).padding(.bottom, 8) }
                if (managing || showQuickEntry || quickHasDraft) && query.isEmpty {
                    Divider()
                    captureBar
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if !managing {
                        Text(verbatim: lens == .today ? "\(agendaDay.year) 年 · \(agendaDay.weekdayLabel)" : "\(store.today.display) · \(store.today.weekdayLabel)")
                            .font(.callout.weight(.medium)).foregroundStyle(agendaTint)
                    }
                    Text(viewTitle).font(.system(size: 31, weight: .bold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if managing {
                    if query.isEmpty {
                        Picker("管理视图", selection: $showsManagementCalendar) {
                            Text("列表").tag(false)
                            Text("月历").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .accessibilityLabel("管理视图").accessibilityIdentifier("manage.layout")
                    }
                    Picker("完成状态", selection: $completionFilter) {
                        ForEach(CompletionFilter.allCases, id: \.self) { filter in Text(filter.rawValue).tag(filter) }
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                    .accessibilityLabel("完成状态").accessibilityIdentifier("manage.completionFilter")
                }
            }
            HStack {
                Text(countLabel(visibleItems.count))
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                if !managing {
                    Label("截止时间", systemImage: "arrow.up")
                        .font(.system(size: 11))
                        .accessibilityLabel("按截止时间从早到晚排列")
                }
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 10)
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
        navigating {
            selectedDay = day == store.today ? nil : day
            managing = false
            lens = .today
        }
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
                case let .group(id, title, color, count):
                    let collapsed = collapsedGroups.contains(id) && query.isEmpty
                    Button {
                        if collapsedGroups.contains(id) { collapsedGroups.remove(id) }
                        else { collapsedGroups.insert(id) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold)).frame(width: 12)
                            Circle().fill(reminderColor(color)).frame(width: 6, height: 6)
                            Text(title).font(.system(size: 12, weight: .medium))
                            Text("\(count)").font(.system(size: 11)).foregroundStyle(.tertiary)
                            Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 0.5)
                        }
                        .foregroundStyle(.secondary).padding(.vertical, 9).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).selectionDisabled().disabled(!query.isEmpty)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .accessibilityLabel("\(collapsed ? "展开" : "折叠") \(title)，\(count) 项")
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
                            if managing {
                                let origin = store.lists.first { $0.id == item.calendarID }
                                let destinations = store.lists.filter { $0.id != item.calendarID && $0.canReceive(from: origin) }
                                Menu("移至列表") {
                                    ForEach(destinations) { list in
                                        Button(listName(list.id)) { move(item, to: list) }
                                    }
                                }.disabled(!isWritable(item) || busyIDs.contains(item.id) || destinations.isEmpty)
                            }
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
        .id("\(managing):\(lens.rawValue):\(agendaDay.display):\(selectedListID)")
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
        let items = visibleItems
        guard managing && selectedListID.isEmpty else { return items.map { .item($0, !managing) } }
        let groups = Dictionary(grouping: items, by: \.calendarID)
        let lists = Dictionary(uniqueKeysWithValues: store.lists.map { ($0.id, $0) })
        let ordered = store.lists.map(\.id) + groups.keys.filter { lists[$0] == nil }.sorted()
        var result: [ReminderDisplayRow] = []
        for id in ordered {
            guard let members = groups[id] else { continue }
            result.append(.group(id, listName(id), lists[id]?.colorHex ?? "#808080", members.count))
            if !query.isEmpty || !collapsedGroups.contains(id) { result += members.map { .item($0, false) } }
        }
        return result
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: !query.isEmpty ? "magnifyingglass" : managing ? "tray" : lens.symbol)
                .font(.system(size: 24)).foregroundStyle(agendaTint)
                .frame(width: 50, height: 50).background(agendaTint.opacity(0.08), in: Circle())
            Text(emptyTitle).font(.system(size: 17, weight: .semibold))
            if !query.isEmpty {
                Button("清除搜索") { searchText = "" }.buttonStyle(.bordered)
            } else if managing && completionFilter != .all {
                Button("显示全部事项") { completionFilter = .all }.buttonStyle(.bordered)
            } else if !managing && lens == .today {
                Button(quickHasDraft ? "继续编辑草稿" : "添加事项", action: beginNewItem).buttonStyle(.bordered)
                    .disabled(showsComposer)
            }
        }
        .padding()
    }

    private var emptyTitle: String {
        if !query.isEmpty { return "没有找到匹配的事项" }
        if managing { return completionFilter == .all ? "这里还没有事项" : "没有\(completionFilter.rawValue)事项" }
        switch lens {
        case .today: return "这一天没有到期的待办"
        case .current: return "当前没有需要关注的事项"
        case .upcoming: return "没有未开始的事项"
        case .overdue: return "没有过期事项"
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

    private func openQuickDetails() {
        guard !quickSaving else { return }
        editor = ReminderEditTarget(item: nil, listID: newList?.id, title: quickTitle,
                                    kind: quickKind, day: Day(quickDue), start: Day(quickStart), due: Day(quickDue), usesQuickDraft: true)
    }

    private func createOnDay(_ day: Day) {
        guard let list = calendarCreationList, editor == nil, !quickSaving else { return }
        editor = ReminderEditTarget(item: nil, listID: list.id, kind: .single, day: day, start: day, due: day)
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
        let previousLens = lens
        let wasManaging = managing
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
                if wasSelected, lens == previousLens, managing == wasManaging, agendaDay == day, selectedListID == scope,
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

    private func move(_ item: ReminderItem, to list: ReminderList) {
        guard !busyIDs.contains(item.id), isWritable(item) else { return }
        busyIDs.insert(item.id)
        errorMessage = nil
        Task {
            defer { busyIDs.remove(item.id) }
            do {
                try await store.save(original: item, title: item.title, notes: item.notes, calendarID: list.id,
                                     kind: item.kind, start: item.start ?? item.due ?? store.today, due: item.due ?? store.today)
            } catch { errorMessage = error.localizedDescription }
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

enum CompletionFilter: String, CaseIterable {
    case all = "全部", pending = "未完成", done = "已完成"

    func includes(_ item: ReminderItem) -> Bool {
        self == .all || (item.isCompleted == (self == .done))
    }
}

extension FocusLens {
    var symbol: String {
        switch self {
        case .today: return "calendar"
        case .current: return "scope"
        case .upcoming: return "sunrise"
        case .overdue: return "clock.badge.exclamationmark"
        }
    }

    var shortcut: Character {
        switch self {
        case .today: return "1"
        case .current: return "2"
        case .upcoming: return "3"
        case .overdue: return "4"
        }
    }
}

extension Notification.Name {
    static let reminderNavigation = Notification.Name("ReminderNavigation")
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
    case group(String, String, String, Int)
    case item(ReminderItem, Bool)

    var id: String {
        switch self {
        case let .group(id, _, _, _): return id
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
        ReminderRules.byDeadline(store.items.filter { FocusLens.current.matches($0, on: store.today) })
    }

    var body: some View {
        let agenda = items
        let visible = agenda.prefix(8)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(shortReminderDay(store.today, relativeTo: store.today, usesRelativeDate: false)) · \(store.today.weekdayLabel)")
                    .font(.caption.weight(.medium)).foregroundStyle(agendaTint)
                HStack(alignment: .firstTextBaseline) {
                    Text("当前关注").font(.system(size: 21, weight: .bold))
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
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items) { item in menuRow(item) }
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
