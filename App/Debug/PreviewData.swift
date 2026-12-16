#if DEBUG
import AppKit

/// In-memory examples only. Demo sessions never ask for or use a Reminders grant.
@MainActor
enum PreviewData {
    static let enabled = CommandLine.arguments.contains("--demo")
    private static var completedCounter = 0

    static func configure() {
        if CommandLine.arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    }

    static func initialState() -> (phase: ReminderStore.Phase, items: [ReminderItem]?)? {
        guard enabled else { return nil }
        if CommandLine.arguments.contains("--denied") { return (.denied, nil) }
        if CommandLine.arguments.contains("--permission") { return (.needsAccess, nil) }
        let sample = sampleState()
        return (sample.phase, sample.items)
    }

    static func sampleState() -> (phase: ReminderStore.Phase, items: [ReminderItem]) {
        let cal = Calendar(identifier: .gregorian)
        let now = PreviewFixtures.referenceDate(in: cal)
        let args = CommandLine.arguments
        let items = args.contains("--empty") ? [] : PreviewFixtures.items(
            chinese: Bundle.main.preferredLocalizations.first == "zh-Hans",
            calendar: cal, edgeCases: args.contains("--edge-cases")
        )
        return (.ready(FocusBoard(items: items, now: now, calendar: cal)), items)
    }

    /// Mirrors EventKit completion in memory for `--demo`: keeps the completed copy and advances repeating items.
    static func complete(_ item: ReminderItem, in items: inout [ReminderItem], now: Date, calendar: Calendar) {
        guard let index = items.firstIndex(where: { $0.id == item.id && !$0.isCompleted }) else { return }
        if item.rules.isEmpty {
            items[index].isCompleted = true
            items[index].completionDate = now
            return
        }
        guard let due = item.due, let next = nextOccurrence(from: due, rules: item.rules, calendar: calendar) else {
            items[index].isCompleted = true
            items[index].completionDate = now
            items[index].rules = []
            return
        }
        completedCounter += 1
        let completed = ReminderItem(
            id: "\(item.id)-completed-\(completedCounter)",
            title: item.title,
            due: item.due,
            rules: [],
            isCompleted: true,
            completionDate: now,
            creationDate: item.creationDate,
            list: item.list,
            account: item.account,
            canComplete: item.canComplete,
            color: item.color,
            priority: item.priority,
            notes: item.notes,
            url: item.url,
            location: item.location,
            alarms: item.alarms
        )
        items[index].due = next.due
        items[index].rules = next.rules
        items.append(completed)
    }

    private static func nextOccurrence(from parts: DateComponents, rules: [RepeatRule],
                                       calendar: Calendar) -> (due: DateComponents, rules: [RepeatRule])? {
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        var source = calendar
        if parts.hour != nil, let zone = parts.timeZone { source.timeZone = zone }
        guard let current = source.date(from: DateComponents(year: year, month: month, day: day,
                                                             hour: parts.hour, minute: parts.minute,
                                                             second: parts.second)) else { return nil }
        let currentDay = source.startOfDay(for: current)
        var earliest: Date?
        var updatedRules: [RepeatRule] = []
        for var rule in rules {
            guard rule.interval > 0, rule.count != 1 else { continue }
            guard let nextDay = nextDay(after: currentDay, rule: rule, calendar: source) else { continue }
            let candidate = source.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                                        second: parts.second ?? 0, of: nextDay) ?? nextDay
            if let end = rule.end, candidate > end { continue }
            if rule.count > 1 { rule.count -= 1 }
            updatedRules.append(rule)
            if earliest == nil || candidate < earliest! { earliest = candidate }
        }
        guard let nextDate = earliest else { return nil }
        let dayParts = source.dateComponents([.year, .month, .day], from: nextDate)
        var nextDue = DateComponents(timeZone: parts.hour == nil ? nil : parts.timeZone,
                                     year: dayParts.year, month: dayParts.month, day: dayParts.day,
                                     hour: parts.hour, minute: parts.minute, second: parts.second)
        nextDue.calendar = parts.calendar
        return (nextDue, updatedRules)
    }

    private static func nextDay(after day: Date, rule: RepeatRule, calendar: Calendar) -> Date? {
        let unit: Calendar.Component
        let frequencyUnit: Calendar.RecurrenceRule.Frequency
        switch rule.frequency {
        case .daily: unit = .day; frequencyUnit = .daily
        case .weekly: unit = .weekOfYear; frequencyUnit = .weekly
        case .monthly: unit = .month; frequencyUnit = .monthly
        case .yearly: unit = .year; frequencyUnit = .yearly
        }
        let complex = !rule.weekdays.isEmpty || !rule.monthDays.isEmpty || !rule.months.isEmpty ||
            !rule.weeks.isEmpty || !rule.yearDays.isEmpty || !rule.positions.isEmpty
        if complex {
            var cal = calendar
            cal.firstWeekday = (1...7).contains(rule.firstWeekday) ? rule.firstWeekday : 2
            let names: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
            let byDay: [Calendar.RecurrenceRule.Weekday] = rule.weekdays.flatMap { weekday -> [Calendar.RecurrenceRule.Weekday] in
                guard (1...7).contains(weekday.day) else { return [] }
                let name = names[weekday.day - 1]
                if weekday.ordinal != 0 { return [.nth(weekday.ordinal, name)] }
                if rule.frequency == .monthly || (rule.frequency == .yearly && !rule.months.isEmpty && rule.weeks.isEmpty && rule.yearDays.isEmpty) {
                    return (1...5).map { .nth($0, name) }
                }
                return [.every(name)]
            }
            let foundationRule = Calendar.RecurrenceRule(
                calendar: cal, frequency: frequencyUnit, interval: rule.interval,
                matchingPolicy: .strict, months: rule.months.map { .init($0) },
                daysOfTheYear: rule.yearDays, daysOfTheMonth: rule.monthDays,
                weeks: rule.weeks, weekdays: byDay, setPositions: rule.positions
            )
            if let horizon = cal.date(byAdding: unit, value: max(rule.interval * 2, 2), to: day),
               let afterDay = cal.date(byAdding: .day, value: 1, to: day),
               let match = foundationRule.recurrences(of: day, in: afterDay..<horizon).first(where: { $0 > day }) {
                return cal.startOfDay(for: match)
            }
        }
        guard let next = calendar.date(byAdding: unit, value: rule.interval, to: day), next > day else { return nil }
        if rule.frequency == .monthly, let month = calendar.dateInterval(of: .month, for: day),
           calendar.date(byAdding: .day, value: 1, to: day) == month.end {
            return calendar.dateInterval(of: .month, for: next).map { calendar.startOfDay(for: $0.end.addingTimeInterval(-1)) }
        }
        return calendar.startOfDay(for: next)
    }
}
#endif
