#if DEBUG
import Foundation

/// Derive each filter independently from the input, never from another filter's rows.
enum FocusMembershipCheck {
    static func matches(_ items: [ReminderItem], now: Date, calendar: Calendar,
                        idsFor: (FocusFilter) -> [String]) -> Bool {
        let today = calendar.startOfDay(for: now)
        var seen = Set<String>()
        var expected: [FocusFilter: Set<String>] = [:]
        for item in items {
            guard seen.insert(item.id).inserted else { return false }
            if item.isCompleted {
                expected[.completed, default: []].insert(item.id)
                continue
            }
            expected[.all, default: []].insert(item.id)
            // Partial date components do not necessarily resolve to a deadline.
            let entry = FocusEntry(item: item, calendar: calendar)
            guard let due = entry.dueDay else {
                expected[.unscheduled, default: []].insert(item.id)
                continue
            }
            guard let start = entry.startDay else { return false }
            if due == today { expected[.today, default: []].insert(item.id) }
            if start <= today && today <= due { expected[.inProgress, default: []].insert(item.id) }
            if due < today { expected[.overdue, default: []].insert(item.id) }
            if start > today { expected[.upcoming, default: []].insert(item.id) }
        }
        return FocusFilter.allCases.allSatisfy { filter in
            let actual = idsFor(filter)
            let wanted = expected[filter] ?? []
            return actual.count == wanted.count && Set(actual) == wanted
        }
    }
}
#endif
