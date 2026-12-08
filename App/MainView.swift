import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Use the property-wrapper API without depending on the newest SDK macro plugin.
typealias UIState<Value> = SwiftUI.State<Value>

struct MainView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @UIState private var destination: ReminderDestination = .focus(.today)
    @AppStorage("calendarReminderList") private var calendarListID = ""
    @UIState private var managementMonth: Day?
    @UIState private var completionFilter: CompletionFilter = .all
    @UIState private var selectedDay: Day?
    @UIState private var calendarSelection: CalendarAgendaSelection?
    @UIState private var showDatePicker = false
    @UIState private var showCompletedForDay = false
    @UIState private var searchText = ""
    @UIState private var selectedItemID: String?
    @UIState private var editor: ReminderEditTarget?
    @UIState private var showListManager = false
    @UIState private var showNewList = false
    @UIState private var editingList: ReminderList?
    @UIState private var pendingDelete: ReminderItem?
    @UIState private var busyIDs: Set<String> = []
    @UIState private var errorMessage: String?
    @UIState private var exportDocument: ReminderExportDocument?
    @UIState private var isExporting = false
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

    private var lens: FocusLens {
        if case let .focus(lens) = destination { return lens }
        return .today
    }
    private var managing: Bool {
        if case .focus = destination { return false }
        return true
    }
    private var showsManagementCalendar: Bool { destination == .calendar }
    private var isDailyAgenda: Bool { destination == .focus(.today) }
    private var agendaDay: Day { selectedDay ?? store.today }
    private var selectedListID: String {
        if case let .collection(id) = destination { return id }
        return showsManagementCalendar ? calendarListID : ""
    }
    private var scheduleSelection: CalendarAgendaSelection { calendarSelection ?? .day(store.today) }
    private var selectedList: ReminderList? { store.lists.first { $0.id == selectedListID } }
    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var viewTitle: String {
        if showsManagementCalendar && query.isEmpty { return "排期月历" }
        if managing { return selectedList.map { listName($0.id) } ?? "所有事项" }
        if isDailyAgenda {
            return shortReminderDay(agendaDay, relativeTo: store.today, usesRelativeDate: true)
        }
        return lens.title
    }

    private func countLabel(_ count: Int) -> String {
        if !query.isEmpty { return "\(count) 项搜索结果" + (managing ? " · 所有日期" : "") }
        return isDailyAgenda ? "\(count) 项待办" : "\(count) 项"
    }

    private var visibleItems: [ReminderItem] {
        let results = store.items.filter { item in
            let inScope = managing
                ? (selectedListID.isEmpty || item.calendarID == selectedListID) && completionFilter.includes(item)
                : lens.matches(item, on: isDailyAgenda ? agendaDay : store.today)
            return inScope && matchesSearch(item)
        }
        return managing ? ReminderRules.forManagement(results) : ReminderRules.byDeadline(results)
    }

    private var completedForDay: [ReminderItem] {
        guard isDailyAgenda else { return [] }
        return ReminderRules.byDeadline(store.items.filter {
            $0.isCompleted && $0.due == agendaDay && matchesSearch($0)
        })
    }

    private func matchesSearch(_ item: ReminderItem) -> Bool {
        query.isEmpty || item.title.localizedStandardContains(query) ||
        item.notes.localizedStandardContains(query) || listName(item.calendarID).localizedStandardContains(query)
    }

    private var newListID: String? {
        selectedList?.id ?? store.defaultListID
    }
    private var calendarCreationList: ReminderList? {
        if let selectedList { return selectedList.isWritable ? selectedList : nil }
        return store.lists.first { $0.id == store.defaultListID && $0.isWritable } ?? store.lists.first(where: \.isWritable)
    }
    private var newList: ReminderList? { store.lists.first { $0.id == (quickListID.isEmpty ? newListID : quickListID) } }
    private var newKind: ScheduleKind {
        if showsManagementCalendar { return scheduleSelection.day == nil ? .unscheduled : .single }
        return managing ? .unscheduled : .single
    }
    private var newDay: Day {
        if managing { return scheduleSelection.day ?? store.today }
        if isDailyAgenda { return agendaDay }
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
                .navigationSplitViewColumnWidth(min: 178, ideal: 207, max: 258)
        } detail: {
            detail
                .toolbar {
                    if #available(macOS 26.0, *) { ToolbarSpacer(.flexible) }
                    ToolbarItem {
                        Button("新建事项", systemImage: "plus", action: beginNewItem)
                            .disabled(!store.permissionGranted)
                            .help("新建事项（⌘N）")
                            .accessibilityIdentifier("reminder.new")
                    }
                }
        }
        .frame(minWidth: 700, minHeight: 540)
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索当前视图")
        .fileExporter(isPresented: $isExporting, document: exportDocument,
                      contentType: .json, defaultFilename: "提醒事项") { result in
            exportDocument = nil
            if case let .failure(error) = result { errorMessage = error.localizedDescription }
        }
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
        .onReceive(NotificationCenter.default.publisher(for: .reminderNew)) { _ in
            guard store.permissionGranted, editor == nil, editingList == nil, !showNewList,
                  !showListManager, !isExporting, pendingDelete == nil else { return }
            beginNewItem()
        }
        .onReceive(NotificationCenter.default.publisher(for: .reminderNavigation)) { notification in
            guard editor == nil, editingList == nil, !showNewList, !showListManager, pendingDelete == nil else { return }
            if let choice = notification.object as? ReminderDestination { navigate(to: choice) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .reminderJumpToToday)) { _ in
            guard editor == nil, editingList == nil, !showNewList, !showListManager, pendingDelete == nil else { return }
            if showsManagementCalendar {
                searchText = ""
                managementMonth = nil
                calendarSelection = nil
            } else {
                navigate(to: .focus(.today))
            }
        }
        .onChange(of: store.lists) { _, lists in
            guard !store.isLoading else { return }
            validateLists(lists)
        }
        .onChange(of: store.isLoading) { _, loading in
            if !loading && store.permissionGranted { validateLists(store.lists) }
        }
        .onChange(of: completionFilter) { _, _ in selectedItemID = nil }
        .onChange(of: scheduleSelection) { _, _ in
            if showsManagementCalendar { closeEntryOnNavigation() }
        }
        .onChange(of: selectedListID) { _, _ in closeEntryOnNavigation() }
        .onChange(of: agendaDay) { _, _ in
            if isDailyAgenda { closeEntryOnNavigation() }
        }
        .onChange(of: searchText) { _, _ in selectedItemID = nil }
        .onChange(of: selectedItemID) { _, itemID in
            guard itemID != nil, editor == nil else { return }
            quickFocused = false
            listFocused = true
        }
    }

    private var sidebar: some View {
        let counts = sidebarCounts
        let selection = Binding<ReminderDestination?>(
            get: { destination },
            set: { if let next = $0, next != destination { navigate(to: next) } }
        )
        return List(selection: selection) {
            Section("关注") {
                ForEach(FocusLens.allCases) { choice in
                    let count = counts.focus[choice, default: 0]
                    sidebarRow(choice.title, symbol: choice.symbol, color: .accentColor, count: count)
                        .tag(ReminderDestination.focus(choice))
                        .accessibilityIdentifier("focus.\(choice.rawValue)")
                        .help("\(choice.title)（⌘\(String(choice.shortcut))）")
                }
            }
            Section("管理") {
                sidebarRow("所有事项", symbol: "tray.full", color: .accentColor, count: store.items.count)
                    .tag(ReminderDestination.collection(""))
                    .accessibilityIdentifier("manage.all")
                    .help("所有事项（⌘5）")
                sidebarRow("排期月历", symbol: "calendar", color: .accentColor)
                    .tag(ReminderDestination.calendar)
                    .accessibilityIdentifier("manage.calendar")
                    .help("排期月历（⌘6）")
            }
            Section {
                ForEach(store.lists) { list in
                    sidebarRow(listName(list.id), symbol: "list.bullet.circle.fill",
                               color: reminderColor(list.colorHex), count: counts.lists[list.id, default: 0])
                        .tag(ReminderDestination.collection(list.id))
                        .help(list.displayTitle)
                        .accessibilityIdentifier("manage.list.\(list.id)")
                        .contextMenu {
                            Button("编辑列表…") { editingList = list }.disabled(!list.isWritable || list.isImmutable)
                            Button("管理列表…") { showListManager = true }
                        }
                }
            } header: {
                HStack(spacing: 8) {
                    Text("我的列表")
                    Spacer(minLength: 0)
                    Button { showNewList = true } label: { Image(systemName: "plus") }
                        .help("新建列表").accessibilityLabel("新建列表").accessibilityIdentifier("list.new")
                    Button { showListManager = true } label: { Image(systemName: "ellipsis.circle") }
                        .help("管理列表").accessibilityLabel("管理列表").accessibilityIdentifier("list.manage")
                }
                .buttonStyle(.borderless)
                .disabled(!store.permissionGranted)
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("reminder.sidebar")
    }

    private var sidebarCounts: (focus: [FocusLens: Int], lists: [String: Int]) {
        var focus: [FocusLens: Int] = [:]
        var lists: [String: Int] = [:]
        for item in store.items {
            lists[item.calendarID, default: 0] += 1
            if FocusLens.today.matches(item, on: isDailyAgenda ? agendaDay : store.today) {
                focus[.today, default: 0] += 1
            }
            switch item.status(on: store.today) {
            case .focus: focus[.current, default: 0] += 1
            case .future: focus[.upcoming, default: 0] += 1
            case .overdue: focus[.overdue, default: 0] += 1
            default: break
            }
        }
        return (focus, lists)
    }

    private func sidebarRow(_ title: String, symbol: String, color: Color, count: Int? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title).lineLimit(1)
            Spacer(minLength: 4)
            if let count, count > 0 {
                Text(count.formatted()).monospacedDigit().font(ReminderDesign.TypeStyle.metadata)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func validateLists(_ lists: [ReminderList]) {
        if !calendarListID.isEmpty && !lists.contains(where: { $0.id == calendarListID }) { calendarListID = "" }
        if case let .collection(id) = destination, !id.isEmpty, !lists.contains(where: { $0.id == id }) {
            navigate(to: .collection(""))
        }
    }

    private func navigate(to next: ReminderDestination) {
        if managing != next.isManagement { completionFilter = .all }
        if next == .focus(.today) { selectedDay = nil }
        searchText = ""
        closeEntryOnNavigation()
        destination = next
    }

    @ViewBuilder private var detail: some View {
        if !store.permissionGranted { permissionView }
        else {
            let items = visibleItems
            let completed = completedForDay
            VStack(alignment: .leading, spacing: 0) {
                if showsManagementCalendar && query.isEmpty {
                    ManagementMonthCalendar(
                        items: items, lists: store.lists, today: store.today,
                        canCreate: calendarCreationList != nil, browsedMonth: $managementMonth,
                        selection: Binding(get: { scheduleSelection }, set: { selection in
                            calendarSelection = selection == .day(store.today) && managementMonth == nil ? nil : selection
                        }),
                        isBusy: { busyIDs.contains($0.id) },
                        edit: editItem, create: createOnDay, complete: toggleCompletion
                    ) { calendarFilters }
                    .padding(.horizontal, ReminderDesign.Space.page).padding(.vertical, ReminderDesign.Space.large)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        header(itemCount: items.count + (query.isEmpty ? 0 : completed.count))
                        if isDailyAgenda && query.isEmpty { dayRibbon }
                        if items.isEmpty && completed.isEmpty {
                            if store.isLoading {
                                ProgressView("正在载入提醒事项…").frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                emptyView.frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        } else {
                            reminderList(rows: rows(for: items, completed: completed))
                        }
                    }
                    .frame(maxWidth: contentWidth)
                    .frame(maxWidth: .infinity)
                }
                if let message = errorMessage ?? store.errorMessage {
                    errorBanner(message)
                        .padding(.horizontal, ReminderDesign.Space.page)
                        .padding(.bottom, ReminderDesign.Space.small)
                }
                if let undo = undoCompletion { completionFeedback(undo)
                    .padding(.horizontal, ReminderDesign.Space.page).padding(.bottom, ReminderDesign.Space.small) }
                if query.isEmpty {
                    Divider()
                    captureBar.frame(maxWidth: contentWidth).frame(maxWidth: .infinity).background(.bar)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(ReminderDesign.canvas)
        }
    }

    private var contentWidth: CGFloat { managing ? .infinity : 876 }

    private func header(itemCount: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ReminderHeading(title: viewTitle) {
                HStack(spacing: ReminderDesign.Space.small) {
                    if showsManagementCalendar && !query.isEmpty {
                        Text("排期月历")
                        Text("·").accessibilityHidden(true)
                    } else if isDailyAgenda && query.isEmpty {
                        Text(agendaCaption)
                        Text("·").accessibilityHidden(true)
                    }
                    Text(countLabel(itemCount)).monospacedDigit()
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if showsManagementCalendar {
                calendarFilters
            } else if managing {
                completionPicker
                Menu {
                    Button("导出此视图的事项为 JSON…", systemImage: "square.and.arrow.up", action: beginExport)
                        .disabled(itemCount == 0 || store.isLoading)
                } label: {
                    Label("更多操作", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                }
                .fixedSize()
                .help("更多操作")
                .accessibilityIdentifier("manage.actions")
            } else if isDailyAgenda {
                dateControls
            }
        }
        .padding(.horizontal, ReminderDesign.Space.page).padding(.vertical, ReminderDesign.Space.large)
    }

    private var agendaCaption: String {
        let locale = Locale(identifier: "zh_CN")
        if agendaDay == store.today || agendaDay == store.today.shiftedDay(1) ||
            agendaDay == store.today.shiftedDay(-1) {
            return agendaDay.date.formatted(.dateTime.month().day().weekday(.wide).locale(locale))
        }
        return agendaDay.date.formatted(.dateTime.weekday(.wide).locale(locale))
    }

    private func beginExport() {
        let items = visibleItems
        guard !items.isEmpty else { return }
        do {
            exportDocument = try ReminderExportDocument(items: items, lists: store.lists)
            isExporting = true
        } catch {
            errorMessage = "无法导出事项：\(error.localizedDescription)"
        }
    }

    private var completionPicker: some View {
        Picker("完成状态", selection: $completionFilter) {
            ForEach(CompletionFilter.allCases, id: \.self) { filter in Text(filter.title).tag(filter) }
        }
        .pickerStyle(.menu).labelsHidden().fixedSize()
        .accessibilityLabel("完成状态").accessibilityIdentifier("manage.completionFilter")
    }

    private var calendarFilters: some View {
        HStack(spacing: 8) {
            Picker("月历列表", selection: $calendarListID) {
                Text("所有列表").tag("")
                ForEach(store.lists) { list in Text(listName(list.id)).tag(list.id) }
                if !calendarListID.isEmpty && selectedList == nil {
                    Text("所选列表").tag(calendarListID)
                }
            }
            .pickerStyle(.menu).labelsHidden()
            .frame(maxWidth: 150)
            .accessibilityLabel("月历列表").accessibilityIdentifier("manage.calendarList")
            completionPicker
        }
    }

    private var dateControls: some View {
        HStack(spacing: 8) {
            if agendaDay != store.today {
                Button("今天") { selectAgendaDay(store.today) }
                    .help("回到今天（⌘T）")
                    .accessibilityIdentifier("agenda.today")
            }
            ReminderIconButton(title: "选择日期", symbol: "calendar", help: "从月历选择日期", bordered: true) {
                showDatePicker.toggle()
            }
            .accessibilityIdentifier("agenda.datePicker")
            .popover(isPresented: $showDatePicker, arrowEdge: .bottom) {
                FocusMonthCalendar(selected: agendaDay, today: store.today, items: store.items) { day in
                    showDatePicker = false
                    selectAgendaDay(day)
                }
                .padding(ReminderDesign.Space.large)
                .frame(width: 282)
            }
        }
    }

    private var dayRibbon: some View {
        FocusWeekStrip(selected: agendaDay, today: store.today, items: store.items, select: selectAgendaDay)
            .padding(.horizontal, ReminderDesign.Space.page).padding(.bottom, ReminderDesign.Space.medium)
    }

    private var captureBar: some View {
        Group {
            if showsComposer { quickComposer }
            else {
                Button(action: beginNewItem) {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle")
                            .font(.system(size: ReminderDesign.completionSize, weight: .medium))
                            .foregroundStyle(ReminderDesign.accent)
                            .frame(width: ReminderDesign.iconTarget, height: ReminderDesign.iconTarget)
                        Text(quickHasDraft ? "继续编辑草稿" : "添加事项").font(ReminderDesign.TypeStyle.label)
                        Spacer()
                        Text("⌘ N").font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, ReminderDesign.Space.xSmall).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("quick.open")
            }
        }
        .padding(.horizontal, ReminderDesign.Space.page).padding(.vertical, ReminderDesign.Space.xSmall)
    }

    private func selectAgendaDay(_ day: Day) {
        guard day != agendaDay else { return }
        selectedDay = day == store.today ? nil : day
        searchText = ""
        closeEntryOnNavigation()
    }

    private func closeEntryOnNavigation() {
        selectedItemID = nil
        showSchedule = false
        showQuickEntry = false
        quickFocused = false
    }

    private func errorBanner(_ message: String) -> some View {
        ReminderFeedback(message: message, tone: .error) {
            ReminderIconButton(title: "关闭错误提示", symbol: "xmark") {
                errorMessage = nil
                store.errorMessage = nil
            }
        }
    }

    private var quickComposer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: ReminderDesign.Space.small) {
                Image(systemName: "circle")
                    .font(.system(size: ReminderDesign.completionSize, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: ReminderDesign.iconTarget, height: ReminderDesign.iconTarget)
                    .accessibilityHidden(true)
                TextField("新建事项", text: $quickTitle)
                    .textFieldStyle(.plain).font(ReminderDesign.TypeStyle.itemTitle)
                    .focused($quickFocused).onSubmit(saveQuickItem).disabled(quickSaving)
                    .accessibilityIdentifier("quick.title")
                    .onExitCommand {
                        if showSchedule { showSchedule = false }
                        else { showQuickEntry = false; quickFocused = false }
                    }
                ReminderIconButton(title: "收起录入", symbol: "xmark", help: "收起录入，保留草稿") {
                    showQuickEntry = false
                    quickFocused = false
                }
            }
            HStack(spacing: 12) {
                Button { showSchedule = true } label: {
                    Label(quickDateLabel, systemImage: quickKind == .range ? "calendar.badge.clock" : "calendar")
                        .font(ReminderDesign.TypeStyle.metadata).lineLimit(1)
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
                        ReminderListDot(color: newList.map { reminderColor($0.colorHex) } ?? .secondary)
                        Text(newList?.title ?? "选择列表").lineLimit(1)
                    }.font(ReminderDesign.TypeStyle.metadata)
                }
                .menuStyle(.borderlessButton).frame(maxWidth: 130, alignment: .leading)
                .help(newList?.displayTitle ?? "选择列表").accessibilityIdentifier("quick.list")
                ReminderIconButton(title: "详情", symbol: "ellipsis.circle", help: "添加备注和详情",
                                   action: openQuickDetails)
                    .accessibilityIdentifier("quick.details")
                Spacer(minLength: 4)
                if quickSaving { ProgressView().controlSize(.small) }
                Button("添加", action: saveQuickItem).buttonStyle(.borderedProminent).controlSize(.small)
                    .disabled(!canQuickSave).accessibilityIdentifier("quick.save")
            }
            .padding(.leading, ReminderDesign.iconTarget + ReminderDesign.Space.small)
            if let quickError { ReminderFeedback(message: quickError, tone: .error) }
            if quickKind == .range && Day(quickStart) > Day(quickDue) {
                ReminderFeedback(message: "截止日期不能早于开始日期。", tone: .error)
            }
            if newList?.isWritable != true {
                ReminderFeedback(message: "请选择可编辑的列表，草稿会为你保留。", tone: .information)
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

    private func reminderList(rows: [ReminderDisplayRow]) -> some View {
        ScrollViewReader { proxy in
            List(selection: $selectedItemID) {
                ForEach(rows) { entry in
                    switch entry {
                    case let .dailyCompleted(count):
                        completedDisclosure(count)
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
                                Text(title).font(ReminderDesign.TypeStyle.label)
                                Text("\(count)").font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.tertiary)
                                Rectangle().fill(ReminderDesign.separator).frame(height: 0.5)
                            }
                            .foregroundStyle(.secondary).padding(.vertical, 9).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).selectionDisabled().disabled(!query.isEmpty)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .accessibilityLabel("\(collapsed ? "展开" : "折叠") \(title)，\(count) 项")
                    case let .item(item, showsList):
                        ReminderRow(item: item, list: store.lists.first { $0.id == item.calendarID },
                                    today: store.today, showsList: showsList, sameDueDay: isDailyAgenda,
                                    isBusy: busyIDs.contains(item.id), isSelected: selectedItemID == item.id,
                                    select: { selectItem(item) },
                                    complete: { toggleCompletion(item) },
                                    edit: { editItem(item) })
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
            .id(ListIdentity(destination: destination, day: isDailyAgenda ? agendaDay : nil))
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 20)
            .environment(\.defaultMinListRowHeight, 24)
            .focusable()
            .focusEffectDisabled()
            .focused($listFocused)
            .onKeyPress(phases: .down, action: handleListKey)
            .onDeleteCommand {
                if let item = selectedItem, isWritable(item) { pendingDelete = item }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: rows.map(\.id))
            .accessibilityIdentifier("reminder.items")
            .accessibilityHint("上下方向键选择事项，回车编辑，空格完成。")
            .onChange(of: selectedItemID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func completedDisclosure(_ count: Int) -> some View {
        let expanded = showCompletedForDay || !query.isEmpty
        return Button {
            let shouldClearSelection = showCompletedForDay && selectedItem?.isCompleted == true
            showCompletedForDay.toggle()
            if shouldClearSelection { selectedItemID = nil }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.caption2.weight(.semibold)).frame(width: 18)
                Text("已完成").font(.callout.weight(.semibold))
                Text(count.formatted()).font(ReminderDesign.TypeStyle.metadata).monospacedDigit()
                Spacer()
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9).padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).selectionDisabled().disabled(!query.isEmpty)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .accessibilityLabel("\(expanded ? "折叠" : "展开")已完成事项，\(count) 项")
        .accessibilityIdentifier("agenda.completed")
    }

    private func rows(for items: [ReminderItem], completed: [ReminderItem]) -> [ReminderDisplayRow] {
        if isDailyAgenda {
            var rows = items.map { ReminderDisplayRow.item($0, true) }
            if !completed.isEmpty {
                rows.append(.dailyCompleted(completed.count))
                if showCompletedForDay || !query.isEmpty { rows += completed.map { .item($0, true) } }
            }
            return rows
        }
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
        ContentUnavailableView {
            Label(emptyTitle, systemImage: !query.isEmpty ? "magnifyingglass" : managing ? "tray" : lens.symbol)
        } actions: {
            if !query.isEmpty {
                Button("清除搜索") { searchText = "" }
            } else if managing && completionFilter != .all {
                Button("显示全部事项") { completionFilter = .all }
            }
        }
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
            if let message = store.errorMessage { ReminderFeedback(message: message, tone: .error) }
        }
    }

    private func completionFeedback(_ undo: CompletionUndo) -> some View {
        ReminderFeedback(message: undo.previous ? "已恢复“\(undo.item.displayTitle)”" : "已完成“\(undo.item.displayTitle)”",
                         tone: .completion, symbol: undo.previous ? "arrow.uturn.backward.circle.fill" : nil) {
            Button("撤销", action: undoLastCompletion)
                .buttonStyle(.borderless).disabled(busyIDs.contains(undo.item.id))
                .keyboardShortcut((showsManagementCalendar || displayedItems.isEmpty) && !showsComposer && query.isEmpty && editor == nil
                                  ? KeyboardShortcut("z", modifiers: .command) : nil)
                .help("撤销上一次完成操作（⌘Z）")
                .accessibilityIdentifier("completion.undo")
            ReminderIconButton(title: "关闭完成提示", symbol: "xmark") { undoCompletion = nil }
        }
        .padding(.top, ReminderDesign.Space.small)
    }

    private var displayedItems: [ReminderItem] {
        rows(for: visibleItems, completed: completedForDay).compactMap { row in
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

    private func createOnDay(_ day: Day?) {
        guard let list = calendarCreationList, editor == nil, !quickSaving else { return }
        editor = ReminderEditTarget(item: nil, listID: list.id,
                                    kind: day == nil ? .unscheduled : .single, day: day, start: day, due: day)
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
        let previousDestination = destination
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
                if wasSelected, destination == previousDestination, agendaDay == day, selectedListID == scope,
                   selectedItemID == nil || selectedItemID == item.id {
                    let remaining = displayedItems
                    selectedItemID = remaining.contains { $0.id == item.id } ? item.id :
                        remaining.first { $0.id == nextID }?.id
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
                if undoCompletion?.item.id == latest.id { undoCompletion = nil }
                if !showsManagementCalendar, displayedItems.contains(where: { $0.id == latest.id }) {
                    selectedItemID = latest.id
                }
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

private struct ReminderExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    private struct Export: Encodable {
        let version = 1
        let items: [Entry]
    }

    private struct Entry: Encodable {
        let title: String
        let notes: String
        let list: String?
        let account: String?
        let startsOn: String?
        let dueOn: String?
        let dueTime: String?
        let dueTimeZone: String?
        let isCompleted: Bool
        let completedAt: Date?
        let isRecurring: Bool
    }

    private let data: Data

    init(items: [ReminderItem], lists: [ReminderList]) throws {
        let listByID = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0) })
        let entries = items.map { item in
            let list = listByID[item.calendarID]
            return Entry(title: item.title, notes: item.notes, list: list?.title, account: list?.sourceTitle,
                         startsOn: Self.dateString(item.start), dueOn: Self.dateString(item.due),
                         dueTime: item.dueTime?.display, dueTimeZone: item.dueTimeZone?.identifier,
                         isCompleted: item.isCompleted, completedAt: item.completionDate, isRecurring: item.hasRecurrence)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        data = try encoder.encode(Export(items: entries))
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    private static func dateString(_ day: Day?) -> String? {
        day.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) }
    }
}

enum CompletionFilter: String, CaseIterable {
    case all = "全部", pending = "未完成", done = "已完成"

    var title: String { self == .all ? "全部状态" : rawValue }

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
    static let reminderNew = Notification.Name("ReminderNew")
    static let reminderJumpToToday = Notification.Name("ReminderJumpToToday")
}

enum ReminderDestination: Hashable {
    case focus(FocusLens)
    case collection(String)
    case calendar

    var isManagement: Bool {
        if case .focus = self { return false }
        return true
    }
}

private struct ListIdentity: Hashable {
    let destination: ReminderDestination
    let day: Day?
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
    case dailyCompleted(Int)
    case group(String, String, String, Int)
    case item(ReminderItem, Bool)

    var id: String {
        switch self {
        case .dailyCompleted: return "day-completed"
        case let .group(id, _, _, _): return "group-" + id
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
        VStack(alignment: .leading, spacing: 12) {
            ReminderHeading(title: "当前关注", level: .section) {
                HStack(spacing: ReminderDesign.Space.small) {
                    Text("\(shortReminderDay(store.today, relativeTo: store.today, usesRelativeDate: false)) · \(store.today.weekdayLabel)")
                    Spacer(minLength: 0)
                    if store.permissionGranted { Text("\(agenda.count) 项").monospacedDigit() }
                }
            }
            if !store.permissionGranted {
                Text("打开主窗口以连接系统提醒事项。").font(.callout).foregroundStyle(.secondary)
            } else if agenda.isEmpty {
                Text("今天没有待办。").font(.callout).foregroundStyle(.secondary).padding(.vertical, 8)
            } else {
                ViewThatFits(in: .vertical) {
                    sections(agenda).fixedSize(horizontal: false, vertical: true)
                    ScrollView { sections(agenda) }.frame(height: 238)
                }
                .frame(maxHeight: 238, alignment: .top)
            }
            if let message = errorMessage {
                ReminderFeedback(message: message, tone: .error)
            }
            if let undo = undoCompletion {
                ReminderFeedback(message: "已完成“\(undo.item.displayTitle)”", tone: .completion) {
                    Button("撤销", action: undoLastCompletion)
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
        .padding(ReminderDesign.Space.large).frame(width: 340)
    }

    private func sections(_ items: [ReminderItem]) -> some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(items) { item in menuRow(item) }
        }
    }

    private func menuRow(_ item: ReminderItem) -> some View {
        let list = store.lists.first { $0.id == item.calendarID }
        return HStack(alignment: .top, spacing: 8) {
            ReminderCompletionButton(item: item, isWritable: list?.isWritable == true,
                                     isBusy: busyIDs.contains(item.id)) { complete(item) }
            VStack(alignment: .leading, spacing: ReminderDesign.Space.xSmall) {
                ReminderItemTitle(item: item).lineLimit(2)
                HStack(spacing: 5) {
                    if let list {
                        ReminderListDot(color: reminderColor(list.colorHex))
                        Text(list.title).lineLimit(1)
                        if !list.isWritable { Image(systemName: "lock").accessibilityLabel("只读") }
                    }
                }
                .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
            }
            .padding(.vertical, 3)
            Spacer(minLength: 4)
            if let deadline = menuDeadline(item) {
                Text(deadline).font(ReminderDesign.TypeStyle.metadata).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize().padding(.top, 4)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func menuDeadline(_ item: ReminderItem) -> String? {
        if item.due == store.today, let time = item.displayedDueTime { return time }
        return deadlineText(item, today: store.today)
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
