import AppKit
import EventKit
import SwiftUI

struct ReminderFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var items: [ReminderItem] = []
    @Published private(set) var lists: [ReminderList] = []
    @Published private(set) var permissionGranted = false
    @Published private(set) var authorizationDenied = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var today = Day(Date())

    let eventStore = EKEventStore()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var refreshTask: Task<Void, Never>?
    private var isRequestingAccess = false
    private var generation = 0

    var defaultListID: String? {
        guard permissionGranted else { return nil }
        if let value = eventStore.defaultCalendarForNewReminders(), value.allowsContentModifications {
            return value.calendarIdentifier
        }
        return lists.first(where: \.isWritable)?.id
    }

    init() {
        updateAuthorization()
        observe(.EKEventStoreChanged, center: .default)
        observe(.NSCalendarDayChanged, center: .default)
        observe(.NSSystemTimeZoneDidChange, center: .default)
        observe(NSApplication.didBecomeActiveNotification, center: .default)
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter)
    }

    deinit {
        refreshTask?.cancel()
        for (center, token) in observers { center.removeObserver(token) }
    }

    private func observe(_ name: Notification.Name, center: NotificationCenter) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scheduleRefresh() }
        }
        observers.append((center, token))
    }

    private func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    private func updateAuthorization() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        permissionGranted = status == .fullAccess
        authorizationDenied = status == .denied || status == .restricted
    }

    func requestAccess() async {
        guard !isRequestingAccess else { return }
        isRequestingAccess = true
        isLoading = true
        defer { isRequestingAccess = false; isLoading = false }
        do {
            _ = try await eventStore.requestFullAccessToReminders()
            await refresh()
        } catch {
            updateAuthorization()
            errorMessage = "无法访问提醒事项：\(error.localizedDescription)"
        }
    }

    func refresh() async {
        today = Day(Date())
        updateAuthorization()
        generation += 1
        let currentGeneration = generation
        guard permissionGranted else {
            items = []
            lists = []
            isLoading = false
            return
        }
        isLoading = true
        let calendars = eventStore.calendars(for: .reminder)
        let predicate = eventStore.predicateForReminders(in: calendars)
        let reminders: [EKReminder]? = await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { continuation.resume(returning: $0) }
        }
        guard currentGeneration == generation else { return }
        updateAuthorization()
        guard permissionGranted else {
            items = []
            lists = []
            isLoading = false
            return
        }
        lists = calendars.map(Self.snapshot).sorted {
            $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending
        }
        if let reminders {
            items = reminders.map(Self.snapshot)
        } else {
            errorMessage = "未能读取系统提醒事项，请重新载入。"
        }
        isLoading = false
    }

    static func snapshot(_ reminder: EKReminder) -> ReminderItem {
        ReminderItem(
            id: reminder.calendarItemIdentifier,
            title: reminder.title ?? "",
            notes: reminder.notes ?? "",
            calendarID: reminder.calendar.calendarIdentifier,
            start: reminder.startDateComponents.flatMap(Day.init(components:)),
            due: reminder.dueDateComponents.flatMap(Day.init(components:)),
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            hasRecurrence: reminder.hasRecurrenceRules,
            hasTime: reminder.startDateComponents?.hour != nil || reminder.dueDateComponents?.hour != nil,
            dueTime: reminder.dueDateComponents.flatMap(ReminderTime.init(components:)),
            dueTimeZone: reminder.dueDateComponents?.timeZone,
            hasZonedStartTime: reminder.startDateComponents?.hour != nil && reminder.startDateComponents?.timeZone != nil
        )
    }

    static func snapshot(_ calendar: EKCalendar) -> ReminderList {
        let color = NSColor(cgColor: calendar.cgColor)?.usingColorSpace(.deviceRGB) ?? .systemBlue
        let hex = String(format: "#%02X%02X%02X", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
        return ReminderList(id: calendar.calendarIdentifier, title: calendar.title,
                            sourceTitle: calendar.source?.title ?? "系统", colorHex: hex,
                            isWritable: calendar.allowsContentModifications, isImmutable: calendar.isImmutable,
                            sourceID: calendar.source?.sourceIdentifier)
    }

    private func requireAccess() throws {
        updateAuthorization()
        guard permissionGranted else { throw ReminderFailure(message: "请先允许访问系统提醒事项。") }
    }

    private func calendar(_ id: String) throws -> EKCalendar {
        try requireAccess()
        guard let value = eventStore.calendar(withIdentifier: id), value.allowedEntityTypes.contains(.reminder) else {
            throw ReminderFailure(message: "这个提醒列表已不存在，请重新选择。")
        }
        return value
    }

    private func reminder(_ id: String) throws -> EKReminder {
        try requireAccess()
        guard let value = eventStore.calendarItem(withIdentifier: id) as? EKReminder else {
            throw ReminderFailure(message: "这条提醒已被删除或移动，请重新载入。")
        }
        guard value.refresh() else { throw ReminderFailure(message: "这条提醒已被删除，请重新载入。") }
        guard value.calendar.allowsContentModifications else {
            throw ReminderFailure(message: "这个提醒列表只允许查看。")
        }
        return value
    }

    // Preserve the original time and time zone when only the civil date is edited.
    private func components(_ day: Day, preserving old: DateComponents?) -> DateComponents {
        var value = day.components
        if let old {
            value.hour = old.hour
            value.minute = old.minute
            value.second = old.second
            value.nanosecond = old.nanosecond
            value.timeZone = old.timeZone
        }
        return value
    }

    func save(original: ReminderItem?, title: String, notes: String, calendarID: String,
              kind: ScheduleKind, start: Day, due: Day, dueTimeChange: DueTimeChange = .unchanged) async throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReminderFailure(message: "请填写事项标题。") }
        let target = try calendar(calendarID)
        guard target.allowsContentModifications else { throw ReminderFailure(message: "所选列表只允许查看。") }
        let record: EKReminder
        if let original { record = try reminder(original.id) }
        else { record = EKReminder(eventStore: eventStore) }
        let desiredStart: Day?
        switch kind {
        case .unscheduled:
            // Preserve native start-only reminders when editing another field.
            desiredStart = original?.kind == .unscheduled ? original?.start : nil
        case .single:
            desiredStart = original?.kind == .single && original?.start == nil ? nil : due
        case .range:
            desiredStart = start
        }
        let desiredDue = kind == .unscheduled ? nil : due
        let startChanged = desiredStart != original?.start
        let dueChanged = desiredDue != original?.due
        if kind == .range && (startChanged || dueChanged) && start > due {
            throw ReminderFailure(message: "开始日期不能晚于截止日期。")
        }
        let clockChanged: Bool
        if case let .set(time) = dueTimeChange {
            clockChanged = kind != .unscheduled && original?.dueTime != time
        } else {
            clockChanged = false
        }

        if let original {
            let current = Self.snapshot(record)
            let removingDeadline = dueChanged && desiredDue == nil
            let clockConflict = (clockChanged || removingDeadline) &&
                (current.dueTime != original.dueTime || current.dueTimeZone != original.dueTimeZone)
            let scheduleConflict = (startChanged || dueChanged) &&
                (current.start != original.start || current.due != original.due)
            let conflict = (title != original.title && current.title != original.title) ||
                (notes != original.notes && current.notes != original.notes) ||
                (calendarID != original.calendarID && current.calendarID != original.calendarID) ||
                scheduleConflict || clockConflict || (clockChanged && !dueChanged && current.due == nil)
            guard !conflict else {
                throw ReminderFailure(message: "正在编辑的字段已在其他地方修改。请保留所需内容，关闭后重新打开此事项再编辑。")
            }
            // EventKit drops the start time zone when it converts a deadline to all-day.
            if clockChanged, case .set(nil) = dueTimeChange, current.requiresTimedDeadline {
                throw ReminderFailure(message: "取消截止时间会改变此事项带时区的开始时间，已保留原设置。")
            }
            if calendarID != original.calendarID {
                guard let sourceID = record.calendar.source?.sourceIdentifier, sourceID == target.source?.sourceIdentifier else {
                    throw ReminderFailure(message: "请选择同一账户中的列表。")
                }
            }
        }

        if original == nil || title != original?.title { record.title = title }
        if original == nil || notes != original?.notes { record.notes = notes.isEmpty ? nil : notes }
        if original == nil || calendarID != original?.calendarID { record.calendar = target }
        let existingDue = record.dueDateComponents
        if startChanged {
            record.startDateComponents = desiredStart.map { components($0, preserving: record.startDateComponents) }
        }
        if dueChanged || clockChanged {
            var value = existingDue
            if dueChanged { value = desiredDue.map { components($0, preserving: existingDue) } }
            if clockChanged, case let .set(time) = dueTimeChange {
                value?.hour = time?.hour
                value?.minute = time?.minute
                value?.second = time?.second
                if time == nil { value?.nanosecond = nil }
            }
            record.dueDateComponents = value
        }
        do { try eventStore.save(record, commit: true) }
        catch { record.reset(); throw error }
        await refresh()
    }

    func setCompleted(_ item: ReminderItem, completed: Bool) async throws {
        let record = try reminder(item.id)
        guard record.isCompleted != completed else { await refresh(); return }
        record.isCompleted = completed
        do { try eventStore.save(record, commit: true) }
        catch { record.reset(); throw error }
        await refresh()
    }

    func delete(_ item: ReminderItem) async throws {
        let record = try reminder(item.id)
        try eventStore.remove(record, commit: true)
        await refresh()
    }

    func saveList(original: ReminderList?, title: String, colorHex: String) async throws {
        try requireAccess()
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReminderFailure(message: "请填写列表名称。") }
        let record: EKCalendar
        if let original {
            record = try calendar(original.id)
            guard !record.isImmutable else { throw ReminderFailure(message: "此列表的属性不允许修改。") }
            if (title != original.title && record.title != original.title) ||
                (colorHex != original.colorHex && Self.snapshot(record).colorHex != original.colorHex) {
                throw ReminderFailure(message: "列表已在其他地方修改，请重新打开后编辑。")
            }
        } else {
            record = EKCalendar(for: .reminder, eventStore: eventStore)
            guard let defaultID = defaultListID, let source = eventStore.calendar(withIdentifier: defaultID)?.source else {
                throw ReminderFailure(message: "请先在系统提醒事项中设置一个可用账户和默认列表。")
            }
            record.source = source
        }
        if original == nil || original?.title != title { record.title = title }
        if original == nil || original?.colorHex != colorHex {
            let hex = colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            guard hex.count == 6, let value = UInt32(hex, radix: 16) else { throw ReminderFailure(message: "列表颜色无效。") }
            record.cgColor = NSColor(red: CGFloat((value >> 16) & 255) / 255,
                                     green: CGFloat((value >> 8) & 255) / 255,
                                     blue: CGFloat(value & 255) / 255, alpha: 1).cgColor
        }
        do { try eventStore.saveCalendar(record, commit: true) }
        catch { record.reset(); throw error }
        await refresh()
    }

    func deleteList(_ list: ReminderList) async throws {
        let record = try calendar(list.id)
        guard !record.isImmutable && record.allowsContentModifications else {
            throw ReminderFailure(message: "这个列表不允许删除。")
        }
        try eventStore.removeCalendar(record, commit: true)
        await refresh()
    }
}
