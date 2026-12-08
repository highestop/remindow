import Foundation

struct Day: Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init?(components: DateComponents) {
        guard let year = components.year,
              let month = components.month,
              let day = components.day,
              (1...9999).contains(year),
              (1...12).contains(month),
              (1...31).contains(day),
              components.era == nil || components.era == 1 else { return nil }

        // Validate the civil date without depending on the device's time zone.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let candidate = DateComponents(year: year, month: month, day: day, hour: 12)
        guard let date = calendar.date(from: candidate) else { return nil }
        let checked = calendar.dateComponents([.year, .month, .day], from: date)
        guard checked.year == year, checked.month == month, checked.day == day else { return nil }

        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date) {
        let calendar = Calendar(identifier: .gregorian)
        let values = calendar.dateComponents([.year, .month, .day], from: date)
        year = values.year!
        month = values.month!
        day = values.day!
    }

    var components: DateComponents {
        // EventKit requires Gregorian components; no time zone means a floating day.
        var result = DateComponents()
        result.calendar = Calendar(identifier: .gregorian)
        result.year = year
        result.month = month
        result.day = day
        return result
    }

    var date: Date {
        // Noon is a more reliable date-picker anchor than midnight around DST changes.
        var values = components
        values.hour = 12
        return values.calendar!.date(from: values)!
    }

    func adding(days: Int) -> Day {
        let calendar = Calendar(identifier: .gregorian)
        return Day(calendar.date(byAdding: .day, value: days, to: date)!)
    }

    func week(firstWeekday: Int) -> [Day] {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: date)
        let first = adding(days: -((weekday - firstWeekday + 7) % 7))
        return (0..<7).map { first.adding(days: $0) }
    }

    var display: String {
        "\(year) 年 \(month) 月 \(day) 日"
    }

    static func < (lhs: Day, rhs: Day) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }
}

enum TaskStatus: String, CaseIterable, Identifiable {
    case focus, future, overdue, completed, unscheduled, needsReview

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "要关注"
        case .future: return "未开始"
        case .overdue: return "已过期"
        case .completed: return "已完成"
        case .unscheduled: return "未安排"
        case .needsReview: return "日期需检查"
        }
    }

    var symbol: String {
        switch self {
        case .focus: return "eye"
        case .future: return "clock"
        case .overdue: return "calendar.badge.exclamationmark"
        case .completed: return "checkmark.circle"
        case .unscheduled: return "tray"
        case .needsReview: return "exclamationmark.triangle"
        }
    }
}

enum FocusLens: String, CaseIterable, Identifiable {
    case today, current, upcoming, overdue

    var id: Self { self }

    var title: String {
        switch self {
        case .today: return "当天"
        case .current: return "当前关注"
        case .upcoming: return "未开始"
        case .overdue: return "已过期"
        }
    }

    func matches(_ item: ReminderItem, on day: Day) -> Bool {
        switch self {
        case .today: return !item.isCompleted && item.due == day
        case .current: return item.status(on: day) == .focus
        case .upcoming: return item.status(on: day) == .future
        case .overdue: return item.status(on: day) == .overdue
        }
    }
}

enum ScheduleKind: String, CaseIterable, Identifiable {
    case unscheduled, single, range

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unscheduled: return "未安排"
        case .single: return "单日"
        case .range: return "区间"
        }
    }
}

struct ReminderTime: Equatable {
    let hour: Int
    let minute: Int
    let second: Int

    init?(components: DateComponents) {
        guard let hour = components.hour else { return nil }
        let minute = components.minute ?? 0
        let second = components.second ?? 0
        guard (0..<24).contains(hour), (0..<60).contains(minute), (0..<60).contains(second) else { return nil }
        self.hour = hour
        self.minute = minute
        self.second = second
    }

    var display: String {
        let clock = String(format: "%02d:%02d", hour, minute)
        return second == 0 ? clock : clock + String(format: ":%02d", second)
    }
}

enum DueTimeChange {
    case unchanged
    case set(ReminderTime?)
}

struct ReminderItem: Identifiable, Equatable {
    let id: String
    let title: String
    let notes: String
    let calendarID: String
    let start: Day?
    let due: Day?
    let isCompleted: Bool
    let completionDate: Date?
    let hasRecurrence: Bool
    let hasTime: Bool
    var dueTime: ReminderTime? = nil
    var dueTimeZone: TimeZone? = nil
    var hasZonedStartTime = false

    var requiresTimedDeadline: Bool { dueTime != nil && hasZonedStartTime }

    var displayedDueTime: String? {
        guard let due, let dueTime else { return nil }
        guard let zone = dueTimeZone, zone != .current else { return dueTime.display }
        let abbreviation = zone.abbreviation(for: deadlineInstant ?? due.date) ?? zone.identifier
        return "\(dueTime.display) \(abbreviation)"
    }

    var deadlineInstant: Date? {
        guard let due, let dueTime else { return nil }
        var components = due.components
        components.timeZone = dueTimeZone ?? .current
        components.hour = dueTime.hour
        components.minute = dueTime.minute
        components.second = dueTime.second
        return components.date
    }

    var kind: ScheduleKind {
        guard let due else { return .unscheduled }
        if let start, start != due { return .range }
        return .single
    }

    func status(on day: Day) -> TaskStatus {
        if isCompleted { return .completed }
        guard let due else { return .unscheduled }
        let firstDay = start ?? due
        if firstDay > due { return .needsReview }
        if day < firstDay { return .future }
        if day > due { return .overdue }
        return .focus
    }
}

struct ReminderList: Identifiable, Equatable {
    let id: String
    let title: String
    let sourceTitle: String
    let colorHex: String
    let isWritable: Bool
    let isImmutable: Bool
    var sourceID: String? = nil

    func canReceive(from original: ReminderList?) -> Bool {
        guard isWritable else { return false }
        guard let original else { return true }
        if id == original.id { return true }
        if let sourceID, let originalID = original.sourceID { return sourceID == originalID }
        return sourceID == nil && original.sourceID == nil && sourceTitle == original.sourceTitle
    }

    var displayTitle: String {
        sourceTitle.isEmpty ? title : "\(title) · \(sourceTitle)"
    }
}

enum ReminderRules {
    static func byDeadline(_ items: [ReminderItem]) -> [ReminderItem] {
        // Resolve floating and zoned times once per item. Civil day remains the primary key.
        let entries = items.map { (item: $0, instant: $0.deadlineInstant) }
        return entries.sorted { lhs, rhs in
            if lhs.item.due != rhs.item.due { return ascending(lhs.item.due, rhs.item.due) }
            // All-day deadlines follow the specific times on that civil day.
            if lhs.instant != rhs.instant { return ascending(lhs.instant, rhs.instant) }
            let leftStart = lhs.item.start ?? lhs.item.due
            let rightStart = rhs.item.start ?? rhs.item.due
            if leftStart != rightStart { return ascending(leftStart, rightStart) }
            return precedesByTitle(lhs.item, rhs.item)
        }.map(\.item)
    }

    static func forManagement(_ items: [ReminderItem]) -> [ReminderItem] {
        items.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted }
            return precedesByTitle(lhs, rhs)
        }
    }

    private static func precedesByTitle(_ lhs: ReminderItem, _ rhs: ReminderItem) -> Bool {
        let comparison = lhs.title.localizedStandardCompare(rhs.title)
        if comparison != .orderedSame { return comparison == .orderedAscending }
        return lhs.id < rhs.id
    }

    private static func ascending<T: Comparable>(_ lhs: T?, _ rhs: T?) -> Bool {
        guard let lhs else { return false }
        guard let rhs else { return true }
        return lhs < rhs
    }
}
