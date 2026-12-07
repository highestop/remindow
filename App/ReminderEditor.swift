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
    @UIState private var isSaving = false
    @UIState private var errorMessage: String?
    @FocusState private var titleFocused: Bool

    init(original: ReminderItem?, initialListID: String?, initialTitle: String = "",
         initialKind: ScheduleKind? = nil, initialDay: Day? = nil, onSave: (() -> Void)? = nil) {
        self.original = original
        self.onSave = onSave
        let firstDay = original.map { $0.start ?? $0.due ?? Day(Date()) } ?? initialDay ?? Day(Date())
        _title = State(initialValue: original?.title ?? initialTitle)
        _notes = State(initialValue: original?.notes ?? "")
        _calendarID = State(initialValue: original?.calendarID ?? initialListID ?? "")
        _kind = State(initialValue: original?.kind ?? initialKind ?? .single)
        _startDate = State(initialValue: firstDay.date)
        _dueDate = State(initialValue: (original?.due ?? firstDay).date)
    }

    private var canEdit: Bool {
        guard let original else { return true }
        return store.lists.first(where: { $0.id == original.calendarID })?.isWritable == true
    }

    private var invalidRange: Bool { kind == .range && Day(startDate) > Day(dueDate) }
    private var canSave: Bool {
        canEdit && !isSaving && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        store.lists.contains(where: { $0.id == calendarID && $0.isWritable }) && !invalidRange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(original == nil ? "新建事项" : "编辑事项")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    if !canEdit {
                        Label("只读", systemImage: "lock")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    TextField("要做什么？", text: $title)
                        .textFieldStyle(.plain)
                        .font(.title2.weight(.semibold))
                        .focused($titleFocused)
                        .accessibilityLabel("标题")
                        .accessibilityIdentifier("reminder.title")
                    TextField("添加备注", text: $notes, axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(1...4)
                        .font(.body)
                        .accessibilityLabel("备注")
                        .accessibilityIdentifier("reminder.notes")
                }
                .disabled(isSaving || !canEdit)

                Divider()
                schedule
                    .disabled(isSaving || !canEdit)
                Divider()

                HStack(spacing: 12) {
                    Label("列表", systemImage: "list.bullet")
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Picker("所属列表", selection: $calendarID) {
                        if calendarID.isEmpty { Text("请选择列表").tag("") }
                        ForEach(store.lists) { list in
                            Text(listLabel(list) + (list.isWritable ? "" : "（只读）"))
                                .tag(list.id).disabled(!list.isWritable)
                        }
                    }
                    .labelsHidden().frame(maxWidth: 340).lineLimit(1)
                    .accessibilityIdentifier("reminder.list")
                }
                .disabled(isSaving || !canEdit)

                if (original?.hasTime == true && kind != .unscheduled) || original?.hasRecurrence == true {
                    preservedDetails
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(.callout).foregroundStyle(.red).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24)

            HStack(spacing: 10) {
                if isSaving { ProgressView().controlSize(.small) }
                Spacer()
                Button(canEdit ? "取消" : "关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction).disabled(isSaving)
                if canEdit {
                    Button(isSaving ? "正在保存…" : (original == nil ? "添加事项" : "保存更改")) { save() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                        .accessibilityIdentifier("reminder.save")
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            if calendarID.isEmpty { calendarID = store.defaultListID ?? "" }
            titleFocused = canEdit
        }
        .interactiveDismissDisabled(isSaving)
    }

    private var schedule: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Text("日期安排").font(.callout.weight(.medium))
                Spacer()
                Picker("安排", selection: $kind) {
                    Text("单日").tag(ScheduleKind.single)
                    Text("区间").tag(ScheduleKind.range)
                    Text("未安排").tag(ScheduleKind.unscheduled)
                }
                .pickerStyle(.segmented).labelsHidden()
                .frame(width: 240)
                .accessibilityIdentifier("reminder.kind")
            }

            if kind == .single {
                HStack {
                    Text("需要关注的日期").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    DatePicker("日期", selection: $dueDate, displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.field)
                        .accessibilityIdentifier("reminder.date")
                }
            } else if kind == .range {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("开始关注").font(.callout).foregroundStyle(.secondary)
                        DatePicker("开始关注", selection: $startDate, displayedComponents: .date)
                            .labelsHidden().datePickerStyle(.field)
                            .accessibilityIdentifier("reminder.start")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.right")
                        .font(.callout).foregroundStyle(.tertiary)
                        .padding(.top, 29)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("截止日期").font(.callout).foregroundStyle(.secondary)
                        DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                            .labelsHidden().datePickerStyle(.field)
                            .accessibilityIdentifier("reminder.due")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if kind != .unscheduled {
                HStack(spacing: 6) {
                    ForEach(datePresets) { preset in
                        Button {
                            startDate = preset.start.date
                            dueDate = preset.due.date
                        } label: {
                            VStack(spacing: 3) {
                                Text(preset.title).font(.callout)
                                Text(preset.dateCaption)
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                        .help(preset.start == preset.due ? preset.due.display : "\(preset.start.display) — \(preset.due.display)")
                        .accessibilityIdentifier("reminder.preset.\(preset.id)")
                    }
                }
            }

            if invalidRange {
                Label("截止日期不能早于开始日期。", systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.red)
                    .accessibilityIdentifier("reminder.invalidRange")
            } else {
                Text(scheduleSummary)
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reminder.scheduleSummary")
            }
        }
    }

    private var preservedDetails: some View {
        HStack(spacing: 14) {
            if original?.hasTime == true && kind != .unscheduled {
                Label("保留原提醒时间", systemImage: "clock")
                    .help("日期按自然日安排，原提醒中的具体时刻保持不变。")
            }
            if original?.hasRecurrence == true {
                Label("系统重复事项", systemImage: "repeat")
                    .help("保留原有重复规则，完成后由系统提供下一期。")
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private var scheduleSummary: String {
        if original?.isCompleted == true {
            return "事项仍会保留在「已完成」中，恢复未完成后再按日期安排显示。"
        }
        switch kind {
        case .unscheduled:
            return "暂不进入关注清单，之后可以随时安排。"
        case .single:
            let day = Day(dueDate)
            if day < store.today { return "\(dateLabel(day)) 已经过期，保存后可在「已过期」查看。" }
            if day == store.today { return "今天进入关注清单，明天仍未完成则归为过期。" }
            return "\(dateLabel(day)) 当天进入关注清单。"
        case .range:
            let start = Day(startDate)
            let due = Day(dueDate)
            if start == due { return "开始与截止是同一天，将作为单日事项显示。" }
            if due < store.today { return "\(dateLabel(start)) — \(dateLabel(due))，保存后可在「已过期」查看。" }
            return "\(dateLabel(start)) 开始关注，\(dateLabel(due)) 截止。"
        }
    }

    private func listLabel(_ list: ReminderList) -> String {
        store.lists.filter { $0.title == list.title }.count > 1 ? list.displayTitle : list.title
    }

    private func dateLabel(_ day: Day) -> String {
        day.year == store.today.year ? "\(day.month) 月 \(day.day) 日" : day.display
    }

    private var dateCalendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.locale = .current
        result.timeZone = .current
        result.firstWeekday = Calendar.current.firstWeekday
        result.minimumDaysInFirstWeek = Calendar.current.minimumDaysInFirstWeek
        return result
    }

    private var datePresets: [DatePreset] {
        let calendar = dateCalendar
        let today = store.today
        func offset(_ days: Int, from date: Date? = nil) -> Day {
            Day(calendar.date(byAdding: .day, value: days, to: date ?? today.date)!)
        }
        if kind == .single {
            let weekendDate = calendar.isDateInWeekend(today.date) ? today.date :
                (calendar.nextWeekend(startingAfter: today.date)?.start ?? offset(1).date)
            let nextMonday = calendar.nextDate(after: today.date,
                                              matching: DateComponents(weekday: 2),
                                              matchingPolicy: .nextTime) ?? offset(7).date
            return [
                DatePreset(id: "today", title: "今天", start: today, due: today),
                DatePreset(id: "tomorrow", title: "明天", start: offset(1), due: offset(1)),
                DatePreset(id: "weekend", title: "本周末", start: Day(weekendDate), due: Day(weekendDate)),
                DatePreset(id: "monday", title: "下周一", start: Day(nextMonday), due: Day(nextMonday))
            ]
        }
        guard let week = calendar.dateInterval(of: .weekOfYear, for: today.date),
              let nextWeek = calendar.dateInterval(of: .weekOfYear, for: week.end) else { return [] }
        return [
            DatePreset(id: "twoDays", title: "今天—明天", start: today, due: offset(1)),
            DatePreset(id: "threeDays", title: "未来 3 天", start: today, due: offset(2)),
            DatePreset(id: "thisWeek", title: "本周内", start: today, due: offset(-1, from: week.end)),
            DatePreset(id: "nextWeek", title: "下周内", start: Day(nextWeek.start), due: offset(-1, from: nextWeek.end))
        ]
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await store.save(original: original, title: title, notes: notes,
                                     calendarID: calendarID, kind: kind,
                                     start: Day(kind == .single ? dueDate : startDate), due: Day(dueDate))
                onSave?()
                dismiss()
            } catch { errorMessage = error.localizedDescription }
            isSaving = false
        }
    }
}

private struct DatePreset: Identifiable {
    let id: String
    let title: String
    let start: Day
    let due: Day

    var dateCaption: String {
        let first = "\(start.month)/\(start.day)"
        let last = "\(due.month)/\(due.day)"
        return start == due ? last : "\(first) — \(last)"
    }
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
                Text("提醒列表").font(.title2.weight(.semibold))
                Text("\(store.lists.count)").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button { editor = ListEditTarget(list: nil) } label: {
                    Label("新建列表", systemImage: "plus")
                }
                .disabled(isDeleting)
            }
            .padding(24)

            if store.lists.isEmpty {
                ContentUnavailableView("还没有提醒列表", systemImage: "list.bullet", description: Text("创建一个列表，用来整理相关事项。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(store.lists) { list in
                        listRow(list)
                    }
                }
                .listStyle(.plain)
                .padding(.horizontal, 12)
            }
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.red).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).padding(.top, 12)
            }
            HStack {
                if isDeleting { ProgressView().controlSize(.small) }
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.cancelAction).disabled(isDeleting)
            }
            .padding(20)
        }
        .frame(width: 570, height: 430)
        .sheet(item: $editor) { target in
            ListEditor(original: target.list).environmentObject(store)
        }
        .alert("删除整个列表？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { list in
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除列表和所有事项", role: .destructive) { deleteList(list) }
        } message: { list in
            Text("“\(list.title)”及其中全部提醒事项将从系统中删除，并同步到其他设备。")
        }
        .interactiveDismissDisabled(isDeleting)
    }

    private func listRow(_ list: ReminderList) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "list.bullet.circle.fill")
                .font(.title2).foregroundStyle(reminderColor(list.colorHex))
            VStack(alignment: .leading, spacing: 3) {
                Text(list.title).font(.body.weight(.medium))
                Text(list.sourceTitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text("\(store.items.filter { $0.calendarID == list.id }.count) 项")
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            if list.isImmutable || !list.isWritable {
                Image(systemName: "lock").foregroundStyle(.secondary)
                    .help(list.isImmutable ? "该列表不可编辑" : "列表内容只读")
            }
            Button("编辑") { editor = ListEditTarget(list: list) }
                .controlSize(.small).disabled(list.isImmutable || isDeleting)
                .accessibilityLabel("编辑列表 \(list.title)")
            Button(role: .destructive) { pendingDelete = list } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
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

private struct ListEditor: View {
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
        VStack(alignment: .leading, spacing: 20) {
            Text(original == nil ? "新建列表" : "编辑列表")
                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Image(systemName: "list.bullet.circle.fill")
                    .font(.title).foregroundStyle(color)
                TextField("列表名称", text: $title)
                    .textFieldStyle(.plain).font(.title3.weight(.semibold))
                    .focused($titleFocused)
                    .accessibilityIdentifier("list.title")
            }
            .disabled(isSaving)
            Divider()
            ColorPicker("列表颜色", selection: $color, supportsOpacity: false)
                .disabled(isSaving)
            HStack {
                Text("账户").foregroundStyle(.secondary)
                Spacer()
                Text(accountTitle)
            }
            .font(.callout)
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.red).textSelection(.enabled)
            }
            HStack(spacing: 10) {
                if isSaving { ProgressView().controlSize(.small) }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction).disabled(isSaving)
                Button(isSaving ? "正在保存…" : "保存") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                    .accessibilityIdentifier("list.save")
            }
        }
        .padding(24).frame(width: 400)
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
