import AppKit
import SwiftUI

struct ReminderEditor: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss
    let original: ReminderItem?
    private let onSave: (() -> Void)?
    @UIState private var title: String
    @UIState private var notes: String
    @UIState private var calendarID: String
    @UIState private var kind: ScheduleKind
    @UIState private var startDate: Date
    @UIState private var dueDate: Date
    @UIState private var hasDueTime: Bool
    @UIState private var clockDate: Date
    @UIState private var isSaving = false
    @UIState private var errorMessage: String?
    @UIState private var initialDraft: EditorDraft?
    @UIState private var asksToDiscard = false
    @FocusState private var titleFocused: Bool

    init(original: ReminderItem?, initialListID: String?, initialTitle: String = "",
         initialKind: ScheduleKind? = nil, initialDay: Day? = nil,
         initialStart: Day? = nil, initialDue: Day? = nil, onSave: (() -> Void)? = nil) {
        self.original = original
        self.onSave = onSave
        let firstDay = original.map { $0.start ?? $0.due ?? Day(Date()) } ?? initialStart ?? initialDay ?? Day(Date())
        let lastDay = original.map { $0.due ?? firstDay } ?? initialDue ?? initialDay ?? firstDay
        _title = State(initialValue: original?.title ?? initialTitle)
        _notes = State(initialValue: original?.notes ?? "")
        _calendarID = State(initialValue: original?.calendarID ?? initialListID ?? "")
        _kind = State(initialValue: original?.kind ?? initialKind ?? .single)
        _startDate = State(initialValue: firstDay.date)
        _dueDate = State(initialValue: lastDay.date)
        let time = original?.dueTime
        _hasDueTime = State(initialValue: time != nil)
        // A fixed UTC date keeps the picker independent of the chosen day and DST.
        let seconds = (time?.hour ?? 9) * 3600 + (time?.minute ?? 0) * 60 + (time?.second ?? 0)
        _clockDate = State(initialValue: Date(timeIntervalSinceReferenceDate: Double(seconds)))
    }

    private var selectedList: ReminderList? { store.lists.first { $0.id == calendarID } }
    private var originalList: ReminderList? { store.lists.first { $0.id == original?.calendarID } }
    private var canEdit: Bool {
        guard let original else { return true }
        return store.lists.first(where: { $0.id == original.calendarID })?.isWritable == true
    }
    private var invalidRange: Bool {
        let start = Day(startDate)
        let due = Day(dueDate)
        return kind == .range && start > due &&
            (original?.kind != .range || original?.start != start || original?.due != due)
    }
    private var draft: EditorDraft {
        EditorDraft(title: title, notes: notes, listID: calendarID, kind: kind,
                    start: kind == .range ? Day(startDate) : nil,
                    due: kind == .unscheduled ? nil : Day(dueDate),
                    time: kind != .unscheduled && hasDueTime ? clockDate : nil)
    }
    private var hasChanges: Bool { initialDraft.map { $0 != draft } ?? false }
    private var canSave: Bool {
        canEdit && (original == nil || hasChanges) && !isSaving && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        selectedList?.canReceive(from: originalList) == true && !invalidRange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ReminderDesign.Space.large) {
            header

            VStack(alignment: .leading, spacing: ReminderDesign.Space.small) {
                TextField("事项标题", text: $title, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...3)
                    .font(ReminderDesign.TypeStyle.fieldTitle)
                    .focused($titleFocused)
                    .accessibilityLabel("标题")
                    .accessibilityIdentifier("reminder.title")
                Divider()
                TextField("添加备注…", text: $notes, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...4)
                    .font(ReminderDesign.TypeStyle.body)
                    .accessibilityLabel("备注")
                    .accessibilityIdentifier("reminder.notes")
            }
            .disabled(isSaving || !canEdit)

            VStack(alignment: .leading, spacing: ReminderDesign.Space.medium) {
                Label("安排", systemImage: "calendar")
                    .font(ReminderDesign.TypeStyle.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                ReminderScheduleFields(kind: $kind, startDate: $startDate, dueDate: $dueDate,
                                       today: store.today, isCompleted: original?.isCompleted == true)
                if kind != .unscheduled {
                    Divider()
                    dueTimeField
                }
            }
            .padding(ReminderDesign.Space.large)
            .reminderPanel()
            .disabled(isSaving || !canEdit)

            if original?.hasRecurrence == true {
                Label("系统重复事项", systemImage: "repeat")
                    .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
                    .help("保留原有重复规则，完成后由系统提供下一期。")
                    .padding(.top, -10)
            }
            if selectedList == nil {
                ReminderFeedback(message: "请选择一个提醒列表。", tone: .information)
            }
            if let errorMessage {
                ReminderFeedback(message: errorMessage, tone: .error)
            }
            Divider()
            footer
        }
        .padding(ReminderDesign.Space.page)
        .frame(width: 508)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            if initialDraft == nil {
                if calendarID.isEmpty { calendarID = store.defaultListID ?? "" }
                initialDraft = draft
            }
            titleFocused = canEdit
        }
        .interactiveDismissDisabled(isSaving || hasChanges)
        .alert("放弃未保存的更改？", isPresented: $asksToDiscard) {
            Button("继续编辑", role: .cancel) {}
            Button("放弃更改", role: .destructive) { dismiss() }
        }
    }

    private var header: some View {
        HStack(spacing: ReminderDesign.Space.medium) {
            Text(original == nil ? "新建事项" : "事项详情")
                .font(ReminderDesign.TypeStyle.sectionTitle).accessibilityAddTraits(.isHeader)
            if !canEdit {
                Label("只读", systemImage: "lock")
                    .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            Picker("列表", selection: $calendarID) {
                if selectedList == nil {
                    Text("请选择列表").tag(calendarID)
                }
                ForEach(store.lists.filter { $0.id == calendarID || $0.canReceive(from: originalList) }) { list in
                    Text(listLabel(list) + (list.isWritable ? "" : "（只读）")).tag(list.id)
                }
            }
            .pickerStyle(.menu).labelsHidden().controlSize(.regular)
            .font(ReminderDesign.TypeStyle.body).lineLimit(1)
            .frame(maxWidth: 190, alignment: .trailing)
            .disabled(isSaving || !canEdit)
            .help(selectedList?.displayTitle ?? "选择事项保存到的系统提醒列表")
            .accessibilityLabel("所属列表")
            .accessibilityIdentifier("reminder.list")
        }
    }

    private var footer: some View {
        ReminderSheetActions(cancelTitle: canEdit ? "取消" : "关闭",
                             saveTitle: canEdit ? (original == nil ? "添加事项" : "保存更改") : nil,
                             saveID: "reminder.save", isBusy: isSaving, canSave: canSave,
                             cancel: {
            if hasChanges { asksToDiscard = true }
            else { dismiss() }
        }, save: save)
    }

    private var dueTimeField: some View {
        HStack(spacing: ReminderDesign.Space.small) {
            Toggle("设置截止时刻", isOn: $hasDueTime)
                .toggleStyle(.checkbox)
                .disabled(original?.requiresTimedDeadline == true)
                .help(original?.requiresTimedDeadline == true ? "保留带时区的开始时间时，事项须保留具体截止时刻。" : "全天事项可添加具体截止时刻")
                .accessibilityIdentifier("reminder.timeEnabled")
            if hasDueTime {
                DatePicker("截止时间", selection: $clockDate, displayedComponents: .hourAndMinute)
                    .labelsHidden().datePickerStyle(.field).controlSize(.small)
                    .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
                    .accessibilityIdentifier("reminder.time")
                if let zone = original?.dueTimeZone, zone != TimeZone.current {
                    Text(zone.identifier).font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
                }
            }
        }
        .font(ReminderDesign.TypeStyle.body)
    }

    private var dueTimeChange: DueTimeChange {
        guard kind != .unscheduled else { return .unchanged }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = calendar.dateComponents([.hour, .minute], from: clockDate)
        // The field edits hours and minutes, so keep any existing seconds.
        components.second = original?.dueTime?.second
        let time = hasDueTime ? ReminderTime(components: components) : nil
        return time == original?.dueTime ? .unchanged : .set(time)
    }

    private func listLabel(_ list: ReminderList) -> String {
        store.lists.filter { $0.title == list.title }.count > 1 ? list.displayTitle : list.title
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await store.save(original: original, title: title, notes: notes,
                                     calendarID: calendarID, kind: kind,
                                     start: Day(kind == .single ? dueDate : startDate), due: Day(dueDate),
                                     dueTimeChange: dueTimeChange)
                onSave?()
                dismiss()
            } catch { errorMessage = error.localizedDescription }
            isSaving = false
        }
    }
}

private struct EditorDraft: Equatable {
    let title: String
    let notes: String
    let listID: String
    let kind: ScheduleKind
    let start: Day?
    let due: Day?
    let time: Date?
}

struct ReminderSchedulePicker: View {
    @Binding var kind: ScheduleKind
    @Binding var startDate: Date
    @Binding var dueDate: Date
    let today: Day

    var body: some View {
        ReminderScheduleFields(kind: $kind, startDate: $startDate, dueDate: $dueDate, today: today)
            .padding(ReminderDesign.Space.large)
            .frame(width: 340)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ReminderScheduleFields: View {
    @Binding var kind: ScheduleKind
    @Binding var startDate: Date
    @Binding var dueDate: Date
    let today: Day
    var isCompleted = false

    private var invalidRange: Bool { kind == .range && Day(startDate) > Day(dueDate) }

    var body: some View {
        VStack(alignment: .leading, spacing: ReminderDesign.Space.medium) {
            LabeledContent("日期安排") {
                Picker("日期安排", selection: $kind) {
                    Text("单日").tag(ScheduleKind.single)
                    Text("区间").tag(ScheduleKind.range)
                    Text("未安排").tag(ScheduleKind.unscheduled)
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small)
                .frame(width: 210)
                .accessibilityIdentifier("reminder.kind")
            }
            .font(ReminderDesign.TypeStyle.body)

            if kind != .unscheduled {
                Divider()
                VStack(spacing: ReminderDesign.Space.small) {
                    if kind == .single {
                        ReminderDateRow(title: "截止日期", selection: $dueDate, today: today,
                                           identifier: "reminder.date")
                    } else {
                        ReminderDateRow(title: "开始日期", selection: $startDate, today: today,
                                           identifier: "reminder.start")
                        ReminderDateRow(title: "截止日期", selection: $dueDate, today: today,
                                           identifier: "reminder.due")
                    }
                }
                .accessibilityElement(children: .contain)
            }

            if kind != .unscheduled {
                HStack(spacing: 6) {
                    ForEach(datePresets) { preset in
                        Button {
                            if kind == .range { startDate = preset.start.date }
                            dueDate = preset.due.date
                        } label: {
                            Text(preset.title)
                                .font(ReminderDesign.TypeStyle.metadata).lineLimit(1)
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                        .tint(matches(preset) ? ReminderDesign.accent : nil)
                        .accessibilityAddTraits(matches(preset) ? .isSelected : [])
                        .help(preset.dates)
                        .accessibilityValue(preset.dates)
                        .accessibilityIdentifier("reminder.preset.\(preset.id)")
                    }
                    if kind == .range {
                        Spacer(minLength: 2)
                        Menu("平移区间") {
                            Button("移至今天开始") {
                                let offset = reminderDateCalendar.dateComponents([.day], from: Day(startDate).date, to: today.date).day ?? 0
                                shiftRange(by: offset)
                            }
                            .disabled(Day(startDate) == today)
                            Divider()
                            Button("推迟 1 天") { shiftRange(by: 1) }
                            Button("推迟 1 周") { shiftRange(by: 7) }
                        }
                        .menuStyle(.borderlessButton).fixedSize().controlSize(.small)
                        .font(ReminderDesign.TypeStyle.metadata)
                        .disabled(invalidRange)
                        .help("一起移动开始和截止日期，保留区间长度")
                        .accessibilityIdentifier("reminder.shiftRange")
                    }
                }
            }

            if invalidRange {
                ReminderFeedback(message: "截止日期不能早于开始日期。", tone: .error)
                    .accessibilityIdentifier("reminder.invalidRange")
            } else {
                Text(scheduleSummary)
                    .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reminder.scheduleSummary")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scheduleSummary: String {
        if isCompleted { return "保留在已完成，恢复后按日期安排显示。" }
        switch kind {
        case .unscheduled:
            return "先记下来，安排日期后再进入关注清单。"
        case .single:
            let day = Day(dueDate)
            if day < today { return "日期已过，保存后归入已过期。" }
            if day == today { return "今天关注，今天结束后未完成则过期。" }
            return "\(dateLabel(day)) 当天关注，结束后未完成则过期。"
        case .range:
            let start = Day(startDate)
            let due = Day(dueDate)
            if start == due { return "开始与截止同一天，按单日事项显示。" }
            if due < today { return "区间已结束，保存后归入已过期。" }
            return "\(dateLabel(start)) 起持续关注，\(dateLabel(due)) 结束后未完成则过期。"
        }
    }

    private func dateLabel(_ day: Day) -> String {
        day.year == today.year ? "\(day.month) 月 \(day.day) 日" : day.display
    }

    private func matches(_ preset: DatePreset) -> Bool {
        Day(dueDate) == preset.due && (kind != .range || Day(startDate) == preset.start)
    }

    private func shiftRange(by days: Int) {
        let calendar = reminderDateCalendar
        guard let start = calendar.date(byAdding: .day, value: days, to: startDate),
              let due = calendar.date(byAdding: .day, value: days, to: dueDate) else { return }
        startDate = start
        dueDate = due
    }

    private var datePresets: [DatePreset] {
        let calendar = reminderDateCalendar
        func offset(_ days: Int, from date: Date? = nil) -> Day {
            Day(calendar.date(byAdding: .day, value: days, to: date ?? today.date)!)
        }
        if kind == .single {
            let weekend = calendar.isDateInWeekend(today.date) ? today.date :
                (calendar.nextWeekend(startingAfter: today.date)?.start ?? offset(1).date)
            return [
                DatePreset(id: "today", title: "今天", start: today, due: today),
                DatePreset(id: "tomorrow", title: "明天", start: offset(1), due: offset(1)),
                DatePreset(id: "weekend", title: "周末", start: Day(weekend), due: Day(weekend))
            ]
        }
        guard let week = calendar.dateInterval(of: .weekOfYear, for: today.date),
              let nextWeek = calendar.dateInterval(of: .weekOfYear, for: week.end) else { return [] }
        return [
            DatePreset(id: "threeDays", title: "3 天", start: today, due: offset(2)),
            DatePreset(id: "thisWeek", title: "本周", start: today, due: offset(-1, from: week.end)),
            DatePreset(id: "nextWeek", title: "下周", start: Day(nextWeek.start), due: offset(-1, from: nextWeek.end))
        ]
    }
}

private struct ReminderDateRow: View {
    let title: String
    @Binding var selection: Date
    let today: Day
    let identifier: String
    @UIState private var isPresented = false

    private var day: Day { Day(selection) }
    private var detail: String {
        let weekdays = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"]
        let weekday = weekdays[reminderDateCalendar.component(.weekday, from: selection) - 1]
        return day.year == today.year ? weekday : "\(day.year) 年 · \(weekday)"
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: ReminderDesign.Space.small) {
                DatePicker(title, selection: $selection, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field)
                    .accessibilityIdentifier(identifier + ".inlineField")
                ReminderIconButton(title: "\(title)，\(day.display)，\(detail)", symbol: "calendar",
                                   help: "在日历中选择\(title)") { isPresented = true }
                .accessibilityIdentifier(identifier)
                .popover(isPresented: $isPresented, arrowEdge: .bottom) { calendarPopover }
            }
        }
        .accessibilityElement(children: .contain)
        .font(ReminderDesign.TypeStyle.body)
        .environment(\.calendar, reminderDateCalendar)
        .environment(\.locale, Locale(identifier: "zh_CN"))
    }

    private var calendarPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(ReminderDesign.TypeStyle.label).foregroundStyle(.secondary)
                Spacer()
                DatePicker(title, selection: $selection, displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field).controlSize(.small)
                    .accessibilityIdentifier(identifier + ".field")
            }
            DatePicker(title, selection: $selection, displayedComponents: .date)
                .labelsHidden().datePickerStyle(.graphical)
                .accessibilityIdentifier(identifier + ".calendar")
            HStack {
                Spacer()
                Button("完成") { isPresented = false }
                    .keyboardShortcut(.defaultAction).controlSize(.small)
            }
        }
        .padding(ReminderDesign.Space.large).frame(width: 286)
        .environment(\.calendar, reminderDateCalendar)
        .environment(\.locale, Locale(identifier: "zh_CN"))
    }
}

private var reminderDateCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = .current
    calendar.timeZone = .current
    calendar.firstWeekday = Calendar.current.firstWeekday
    calendar.minimumDaysInFirstWeek = Calendar.current.minimumDaysInFirstWeek
    return calendar
}

private struct DatePreset: Identifiable {
    let id: String
    let title: String
    let start: Day
    let due: Day

    var dates: String { start == due ? due.display : "\(start.display) 至 \(due.display)" }
}

struct ListManagerView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss
    @UIState private var editor: ListEditTarget?
    @UIState private var pendingDelete: ReminderList?
    @UIState private var isDeleting = false
    @UIState private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                ReminderHeading(title: "提醒列表", level: .section) {
                    Text("\(store.lists.count) 个列表").monospacedDigit()
                }
                Spacer()
                Button { editor = ListEditTarget(list: nil) } label: {
                    Label("新建列表", systemImage: "plus")
                }
                .controlSize(.small)
                .disabled(isDeleting)
            }
            .padding(ReminderDesign.Space.page)

            if store.lists.isEmpty {
                ContentUnavailableView("还没有提醒列表", systemImage: "list.bullet", description: Text("创建一个列表，用来整理相关事项。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.lists) { list in
                        listRow(list)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                    }
                }
                .listStyle(.plain)
                .padding(.horizontal, 12)
            }
            if let errorMessage {
                ReminderFeedback(message: errorMessage, tone: .error)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).padding(.top, 12)
            }
            ReminderSheetActions(cancelTitle: "完成", isBusy: isDeleting, cancel: { dismiss() })
                .padding(ReminderDesign.Space.page)
        }
        .frame(width: 560, height: 430)
        .sheet(item: $editor) { target in
            ListEditor(original: target.list).environmentObject(store)
        }
        .alert("删除整个列表？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { list in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除列表和所有事项", role: .destructive) { deleteList(list) }
        } message: { list in
            Text("“\(list.title)”及其中全部提醒事项将从系统中删除。如果列表使用 iCloud，删除也会同步到其他设备。")
        }
        .interactiveDismissDisabled(isDeleting)
    }

    private func listRow(_ list: ReminderList) -> some View {
        HStack(spacing: ReminderDesign.Space.medium) {
            Image(systemName: "list.bullet.circle.fill")
                .font(.system(size: ReminderDesign.completionSize, weight: .medium)).foregroundStyle(reminderColor(list.colorHex))
                .frame(width: ReminderDesign.iconTarget)
            VStack(alignment: .leading, spacing: 3) {
                Text(list.title).font(ReminderDesign.TypeStyle.itemTitle)
                Text(list.sourceTitle).font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text("\(store.items.filter { $0.calendarID == list.id }.count) 项")
                .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary).monospacedDigit()
            if list.isImmutable || !list.isWritable {
                Image(systemName: "lock").foregroundStyle(.secondary)
                    .help(list.isImmutable ? "该列表不可编辑" : "列表内容只读")
            }
            Button("编辑") { editor = ListEditTarget(list: list) }
                .buttonStyle(.borderless).font(ReminderDesign.TypeStyle.body)
                .disabled(list.isImmutable || isDeleting)
                .accessibilityLabel("编辑列表 \(list.title)")
            Button(role: .destructive) { pendingDelete = list } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .font(ReminderDesign.TypeStyle.body)
            .help("删除列表及其中的所有事项")
            .accessibilityLabel("删除列表 \(list.title)")
            .disabled(list.isImmutable || !list.isWritable || isDeleting)
        }
        .padding(.vertical, 8)
    }

    private func deleteList(_ list: ReminderList) {
        pendingDelete = nil
        isDeleting = true
        errorMessage = nil
        Task {
            do { try await store.deleteList(list) }
            catch { errorMessage = error.localizedDescription }
            isDeleting = false
        }
    }
}

private struct ListEditTarget: Identifiable {
    let id = UUID()
    let list: ReminderList?
}

struct ListEditor: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss
    let original: ReminderList?
    @UIState private var title: String
    @UIState private var color: Color
    @UIState private var isSaving = false
    @UIState private var errorMessage: String?
    @FocusState private var titleFocused: Bool

    init(original: ReminderList?) {
        self.original = original
        _title = State(initialValue: original?.title ?? "")
        _color = State(initialValue: reminderColor(original?.colorHex ?? "#3478F6"))
    }

    private var accountTitle: String {
        if let original { return original.sourceTitle }
        return store.lists.first(where: { $0.id == store.defaultListID })?.sourceTitle ?? "默认提醒账户"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ReminderDesign.Space.large) {
            Text(original == nil ? "新建列表" : "编辑列表")
                .font(ReminderDesign.TypeStyle.sectionTitle).accessibilityAddTraits(.isHeader)
            HStack(spacing: ReminderDesign.Space.medium) {
                Image(systemName: "list.bullet.circle.fill")
                    .font(.system(size: 26)).foregroundStyle(color)
                TextField("列表名称", text: $title, axis: .vertical)
                    .textFieldStyle(.plain).font(ReminderDesign.TypeStyle.fieldTitle).lineLimit(1...2)
                    .focused($titleFocused)
                    .accessibilityIdentifier("list.title")
            }
            .disabled(isSaving)
            VStack(spacing: ReminderDesign.Space.large) {
                ColorPicker("列表颜色", selection: $color, supportsOpacity: false)
                    .disabled(isSaving)
                HStack {
                    Text("账户").foregroundStyle(.secondary)
                    Spacer()
                    Text(accountTitle)
                }
            }
            .font(ReminderDesign.TypeStyle.body)
            .padding(ReminderDesign.Space.large)
            .reminderPanel()
            if let errorMessage {
                ReminderFeedback(message: errorMessage, tone: .error)
            }
            Divider()
            ReminderSheetActions(saveTitle: "保存", saveID: "list.save", isBusy: isSaving,
                                 canSave: !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                 cancel: { dismiss() }, save: save)
        }
        .padding(ReminderDesign.Space.page).frame(width: 420)
        .onAppear { titleFocused = true }
        .interactiveDismissDisabled(isSaving)
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await store.saveList(original: original, title: title, colorHex: hexString(color))
                dismiss()
            } catch { errorMessage = error.localizedDescription }
            isSaving = false
        }
    }
}

func reminderColor(_ hex: String) -> Color {
    let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x3478F6
    return Color(red: Double((value >> 16) & 255) / 255,
                 green: Double((value >> 8) & 255) / 255,
                 blue: Double(value & 255) / 255)
}

private func hexString(_ color: Color) -> String {
    guard let rgb = NSColor(color).usingColorSpace(.deviceRGB) else { return "#3478F6" }
    return String(format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()),
                  Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
}
