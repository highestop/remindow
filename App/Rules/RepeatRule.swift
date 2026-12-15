import Foundation

/// A snapshot of a system rule. Never generate new reminders or infer a series from past completions.
struct RepeatRule {
    enum Frequency { case daily, weekly, monthly, yearly }

    struct Weekday {
        var day: Int
        var ordinal = 0
    }

    var frequency: Frequency
    var interval = 1
    var weekdays: [Weekday] = []
    var monthDays: [Int] = []
    var months: [Int] = []
    var weeks: [Int] = []
    var yearDays: [Int] = []
    var positions: [Int] = []
    var firstWeekday = 0
    var end: Date?
    var count = 0

    /// Resolve the previous boundary on the same calendar as the recurrence pattern.
    func previousDay(before day: Date, calendar: Calendar) -> Date? {
        guard interval > 0 else { return nil }
        let unit: Calendar.Component
        switch frequency {
        case .daily: unit = .day
        case .weekly: unit = .weekOfYear
        case .monthly: unit = .month
        case .yearly: unit = .year
        }
        guard let prior = calendar.date(byAdding: unit, value: -interval, to: day), prior < day else { return nil }
        if let custom = previousMatch(before: day, unit: unit, calendar: calendar) {
            return calendar.startOfDay(for: custom)
        }
        // A month-end deadline tracks the end of the previous month, even after a short month.
        if frequency == .monthly, let month = calendar.dateInterval(of: .month, for: day),
           calendar.date(byAdding: .day, value: 1, to: day) == month.end {
            return calendar.dateInterval(of: .month, for: prior).map { calendar.startOfDay(for: $0.end.addingTimeInterval(-1)) }
        }
        return calendar.startOfDay(for: prior)
    }

    /// Only inspect the current and previous active calendar periods. A missing day (e.g. Nov 31)
    /// falls back to calendar arithmetic rather than stretching the focus period over skipped months.
    private func previousMatch(before day: Date, unit: Calendar.Component, calendar: Calendar) -> Date? {
        typealias Rule = Calendar.RecurrenceRule
        let frequencyUnit: Rule.Frequency
        var byMonth = months
        var byWeekday = weekdays
        var byPosition = positions
        switch frequency {
        case .daily: return nil
        case .weekly:
            guard weekdays.count > 1 else { return nil }
            frequencyUnit = .weekly
        case .monthly:
            guard !weekdays.isEmpty || monthDays.count > 1 || (monthDays.first ?? 0) < -1 else { return nil }
            frequencyUnit = .monthly
        case .yearly:
            guard months.count > 1 || !monthDays.isEmpty || !weekdays.isEmpty ||
                    !yearDays.isEmpty || !weeks.isEmpty else { return nil }
            frequencyUnit = .yearly
            if months.isEmpty && weeks.isEmpty && yearDays.isEmpty {
                // With no explicit month, a single ordinal weekday is ranked across the year.
                if weekdays.count == 1, weekdays[0].ordinal != 0, monthDays.isEmpty, positions.isEmpty {
                    byPosition = [weekdays[0].ordinal]
                    byWeekday[0].ordinal = 0
                }
                if byWeekday.allSatisfy({ $0.ordinal == 0 }) { byMonth = Array(1...12) }
            }
        }

        var cal = calendar
        cal.firstWeekday = (1...7).contains(firstWeekday) ? firstWeekday : 2
        guard let period = cal.dateInterval(of: unit, for: day),
              let anchor = cal.date(byAdding: unit, value: -interval, to: period.start), anchor < day else { return nil }
        let days: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let byDay: [Rule.Weekday] = byWeekday.flatMap { weekday -> [Rule.Weekday] in
            guard (1...7).contains(weekday.day) else { return [] }
            let name = days[weekday.day - 1]
            if weekday.ordinal != 0 { return [.nth(weekday.ordinal, name)] }
            // Some Foundation versions expand .every only once per month before applying setPositions.
            if frequency == .monthly || (frequency == .yearly && !byMonth.isEmpty && weeks.isEmpty && yearDays.isEmpty) {
                return (1...5).map { .nth($0, name) }
            }
            return [.every(name)]
        }
        var byMonthDay = monthDays
        if frequency == .yearly, !months.isEmpty, byDay.isEmpty, weeks.isEmpty,
           yearDays.isEmpty, byMonthDay.isEmpty {
            byMonthDay = [cal.component(.day, from: day)]
        }
        let rule = Rule(calendar: cal, frequency: frequencyUnit, interval: interval,
                        matchingPolicy: .strict, months: byMonth.map { .init($0) },
                        daysOfTheYear: yearDays, daysOfTheMonth: byMonthDay,
                        weeks: weeks, weekdays: byDay, setPositions: byPosition)
        return rule.recurrences(of: anchor, in: anchor..<day).filter { $0 < day }.max()
    }
}
