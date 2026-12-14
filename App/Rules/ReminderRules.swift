import Foundation

/// The six smart lists at the top of the sidebar.
enum SmartList: String, CaseIterable, Identifiable, Hashable {
    case today
    case inProgress
    case upcoming
    case overdue
    case completed
    case all

    var id: String { rawValue }
}

/// Where an incomplete, dated reminder sits relative to the current time.
enum ReminderPhase: Equatable {
    case upcoming
    case inProgress
    case overdue
}

/// The two system date fields that drive every rule.
/// `start` maps to `EKReminder.startDateComponents`, `due` (the end) to `dueDateComponents`.
struct ReminderSchedule: Equatable {
    var start: DateComponents?
    var due: DateComponents?

    var isEmpty: Bool { start == nil && due == nil }
}

/// A resolved time span. `end` is exclusive.
struct ReminderSpan: Equatable {
    var start: Date
    var end: Date
    /// Start of the calendar day that contains the start.
    var startDay: Date
    /// Start of the calendar day that contains the end (the due day).
    var endDay: Date
}

/// A value snapshot of a system reminder. EventKit objects never leave the store.
struct ReminderItem: Identifiable, Equatable {
    let id: String
    var listID: String
    var title: String
    var notes: String?
    var url: URL?
    var schedule: ReminderSchedule
    var priority: Int
    var isCompleted: Bool
    var completionDate: Date?
    var creationDate: Date?
    var isRecurring: Bool
    /// Short repeat label, such as `Weekly`, when the reminder repeats.
    var repeatLabel: String?

    init(
        id: String,
        listID: String,
        title: String,
        notes: String? = nil,
        url: URL? = nil,
        schedule: ReminderSchedule = ReminderSchedule(),
        priority: Int = 0,
        isCompleted: Bool = false,
        completionDate: Date? = nil,
        creationDate: Date? = nil,
        isRecurring: Bool = false,
        repeatLabel: String? = nil
    ) {
        self.id = id
        self.listID = listID
        self.title = title
        self.notes = notes
        self.url = url
        self.schedule = schedule
        self.priority = priority
        self.isCompleted = isCompleted
        self.completionDate = completionDate
        self.creationDate = creationDate
        self.isRecurring = isRecurring
        self.repeatLabel = repeatLabel
    }
}

/// EventKit priority values, which follow the iCalendar scale.
enum ReminderPriority: Int, CaseIterable, Identifiable {
    case none = 0
    case high = 1
    case medium = 5
    case low = 9

    var id: Int { rawValue }

    /// Buckets any stored value the same way the system app does.
    init(storedValue: Int) {
        switch storedValue {
        case 1...4: self = .high
        case 5: self = .medium
        case 6...9: self = .low
        default: self = .none
        }
    }

    /// The exclamation marks shown before a title.
    var marks: String {
        switch self {
        case .none: return ""
        case .low: return "!"
        case .medium: return "!!"
        case .high: return "!!!"
        }
    }
}

enum ReminderRules {
    // MARK: Resolving dates

    static func hasTime(_ components: DateComponents) -> Bool {
        components.hour != nil
    }

    /// Resolves stored components to an absolute date.
    /// Date-only components resolve to the start of that day in the given calendar.
    /// Timed components use their own time zone when they carry one, otherwise they float.
    static func date(from components: DateComponents, calendar: Calendar) -> Date? {
        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }
        var resolver = calendar
        var parts = DateComponents(year: year, month: month, day: day)
        if hasTime(components) {
            if let zone = components.timeZone {
                resolver.timeZone = zone
            }
            parts.hour = components.hour
            parts.minute = components.minute ?? 0
            parts.second = components.second ?? 0
        }
        return resolver.date(from: parts)
    }

    /// Resolves a schedule into a span.
    /// - Missing start: the span starts at the beginning of the due day.
    /// - Missing due: the span ends at the end of the start day.
    /// - Date-only due: the span ends at the end of that day.
    /// - Timed due: the span includes the whole due minute.
    static func span(for schedule: ReminderSchedule, calendar: Calendar) -> ReminderSpan? {
        let startDate = schedule.start.flatMap { date(from: $0, calendar: calendar) }
        let dueDate = schedule.due.flatMap { date(from: $0, calendar: calendar) }

        let start: Date
        if let startDate {
            start = startDate
        } else if let dueDate {
            start = calendar.startOfDay(for: dueDate)
        } else {
            return nil
        }
        let startDay = calendar.startOfDay(for: start)

        let end: Date
        let endDay: Date
        if let dueDate, let due = schedule.due {
            endDay = calendar.startOfDay(for: dueDate)
            end = hasTime(due) ? dueDate.addingTimeInterval(60) : nextDay(after: endDay, calendar: calendar)
        } else {
            endDay = startDay
            end = nextDay(after: startDay, calendar: calendar)
        }
        return ReminderSpan(start: start, end: end, startDay: startDay, endDay: endDay)
    }

    static func nextDay(after day: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) ?? day.addingTimeInterval(86_400)
    }

    // MARK: Status

    /// Overdue once the span has ended, upcoming before it starts, in progress otherwise.
    /// A span whose end precedes its start is overdue once the end has passed.
    static func phase(of span: ReminderSpan, now: Date) -> ReminderPhase {
        if now >= span.end { return .overdue }
        if now < span.start { return .upcoming }
        return .inProgress
    }

    /// Both the start and the end fall on the current calendar day.
    static func isToday(_ span: ReminderSpan, now: Date, calendar: Calendar) -> Bool {
        let today = calendar.startOfDay(for: now)
        return span.startDay == today && span.endDay == today
    }

    /// Whether a reminder belongs to a smart list.
    /// `ignoringCompletion` keeps a reminder that was just completed in place while its checkmark animates.
    static func matches(
        _ item: ReminderItem,
        smartList: SmartList,
        now: Date,
        calendar: Calendar,
        ignoringCompletion: Bool = false
    ) -> Bool {
        matches(
            item,
            span: span(for: item.schedule, calendar: calendar),
            smartList: smartList,
            now: now,
            calendar: calendar,
            ignoringCompletion: ignoringCompletion
        )
    }

    /// Same as `matches(_:smartList:now:calendar:ignoringCompletion:)` with a precomputed span.
    static func matches(
        _ item: ReminderItem,
        span: ReminderSpan?,
        smartList: SmartList,
        now: Date,
        calendar: Calendar,
        ignoringCompletion: Bool = false
    ) -> Bool {
        if smartList == .completed {
            return item.isCompleted
        }
        if item.isCompleted && !ignoringCompletion {
            return false
        }
        if smartList == .all {
            return true
        }
        guard let span else {
            return false
        }
        switch smartList {
        case .today: return isToday(span, now: now, calendar: calendar)
        case .inProgress: return phase(of: span, now: now) == .inProgress
        case .upcoming: return phase(of: span, now: now) == .upcoming
        case .overdue: return phase(of: span, now: now) == .overdue
        case .all: return true
        case .completed: return false
        }
    }

    // MARK: Sorting

    /// Sorts reminders for a smart list.
    /// - Completed: most recently completed first.
    /// - All active smart lists (`today`, `inProgress`, `upcoming`, `overdue`, `all`):
    ///   dated before undated, comparing dates first then times —
    ///   earliest end date -> earliest start date -> earliest end time -> earliest start time.
    ///   Undated reminders follow in creation order.
    static func sorted(_ items: [ReminderItem], for smartList: SmartList, calendar: Calendar) -> [ReminderItem] {
        switch smartList {
        case .completed:
            return items.sorted { lhs, rhs in
                let left = lhs.completionDate ?? .distantPast
                let right = rhs.completionDate ?? .distantPast
                if left != right { return left > right }
                return tieBreak(lhs, rhs)
            }
        case .today, .inProgress, .upcoming, .overdue, .all:
            return sortedByDateThenTime(items, calendar: calendar)
        }
    }

    private static func sortedByDateThenTime(_ items: [ReminderItem], calendar: Calendar) -> [ReminderItem] {
        let keyed = items.map { (item: $0, span: span(for: $0.schedule, calendar: calendar)) }
        return keyed.sorted { lhs, rhs in
            switch (lhs.span, rhs.span) {
            case let (left?, right?):
                // 1. Dates first: earlier end day, then earlier start day.
                if left.endDay != right.endDay { return left.endDay < right.endDay }
                if left.startDay != right.startDay { return left.startDay < right.startDay }
                // 2. Then times: earlier end time (timed before all-day), then earlier start time.
                if left.end != right.end { return left.end < right.end }
                if left.start != right.start { return left.start < right.start }
                return tieBreak(lhs.item, rhs.item)
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return creationOrder(lhs.item, rhs.item)
            }
        }.map(\.item)
    }

    /// Order inside a list. EventKit does not expose the system's manual order,
    /// so incomplete reminders follow creation order and completed ones follow at the end.
    static func sortedForList(_ items: [ReminderItem]) -> [ReminderItem] {
        items.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted }
            if lhs.isCompleted {
                let left = lhs.completionDate ?? .distantPast
                let right = rhs.completionDate ?? .distantPast
                if left != right { return left > right }
            }
            return creationOrder(lhs, rhs)
        }
    }

    private static func creationOrder(_ lhs: ReminderItem, _ rhs: ReminderItem) -> Bool {
        let left = lhs.creationDate ?? .distantPast
        let right = rhs.creationDate ?? .distantPast
        if left != right { return left < right }
        return lhs.id < rhs.id
    }

    private static func tieBreak(_ lhs: ReminderItem, _ rhs: ReminderItem) -> Bool {
        let order = lhs.title.localizedStandardCompare(rhs.title)
        if order != .orderedSame { return order == .orderedAscending }
        return creationOrder(lhs, rhs)
    }

    // MARK: Search

    static func matches(_ item: ReminderItem, search query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if item.title.localizedStandardContains(trimmed) { return true }
        return item.notes?.localizedStandardContains(trimmed) ?? false
    }

    // MARK: Building components

    /// Anchor newly entered times to an instant. Leave calendar days and existing zones alone.
    static func forStorage(_ value: DateComponents?, calendar: Calendar) -> DateComponents? {
        guard var value, hasTime(value), value.timeZone == nil else { return value }
        value.timeZone = calendar.timeZone
        return value
    }

    /// Use the same effective range for display, sorting and status on every reader.
    /// An external edit can move only the deadline. Never repair it by writing on read.
    static func systemSchedule(start: DateComponents?, due: DateComponents?, calendar: Calendar) -> ReminderSchedule {
        let schedule = ReminderSchedule(start: normalizedStart(start, due: due), due: due)
        guard let start = schedule.start, let due,
              let span = span(for: schedule, calendar: calendar), span.start >= span.end,
              let deadline = date(from: due, calendar: calendar) else { return schedule }
        // Match the editor's one-hour lead for timed ranges. Otherwise use the due day.
        let timed = hasTime(start) && hasTime(due)
        let adjusted = components(for: timed ? deadline.addingTimeInterval(-3600) : deadline,
                                  includesTime: timed, timeZone: due.timeZone, calendar: calendar)
        return ReminderSchedule(start: adjusted, due: due)
    }

    /// Reads the stored start the way it was entered.
    /// - EventKit fills a missing start with the due date, so a start equal to the due date counts as no start.
    /// - EventKit stores a date-only start as midnight, so a midnight start reads as date-only.
    /// Both keep the same resolved span.
    static func normalizedStart(_ start: DateComponents?, due: DateComponents?) -> DateComponents? {
        guard var components = start else { return nil }
        if due != nil && sameValue(components, due) { return nil }
        guard hasTime(components),
              components.hour == 0, (components.minute ?? 0) == 0, (components.second ?? 0) == 0
        else { return components }
        components.hour = nil
        components.minute = nil
        components.second = nil
        components.timeZone = nil
        return components
    }

    /// Compares the fields this app reads and writes, ignoring extra components the system may attach.
    static func sameValue(_ lhs: DateComponents?, _ rhs: DateComponents?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (left?, right?):
            guard left.year == right.year, left.month == right.month, left.day == right.day else { return false }
            // A midnight time and a date-only value on the same day are the same moment to EventKit.
            guard hasTime(left) == hasTime(right) else {
                let timed = hasTime(left) ? left : right
                return timed.hour == 0 && (timed.minute ?? 0) == 0
            }
            if !hasTime(left) { return true }
            // EventKit may drop the zone on save, so a missing zone on either side matches any zone.
            let sameZone = left.timeZone == nil || right.timeZone == nil
                || left.timeZone?.identifier == right.timeZone?.identifier
            return left.hour == right.hour && (left.minute ?? 0) == (right.minute ?? 0) && sameZone
        default:
            return false
        }
    }

    /// Builds components for a date. Date-only values carry no time zone.
    /// Timed values keep `timeZone`, which callers take from the stored value or the current zone.
    static func components(for date: Date, includesTime: Bool, timeZone: TimeZone?, calendar: Calendar) -> DateComponents {
        if includesTime {
            var resolver = calendar
            if let timeZone { resolver.timeZone = timeZone }
            var parts = resolver.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            parts.timeZone = timeZone
            return parts
        }
        return calendar.dateComponents([.year, .month, .day], from: date)
    }
}
