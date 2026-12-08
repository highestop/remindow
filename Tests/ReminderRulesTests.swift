import Foundation

@main
enum ReminderRulesTests {
    static var checks = 0

    static func main() {
        let today = day(2026, 12, 7)
        let single = item("single", start: today, due: today)
        expect(single.status(on: day(2026, 12, 6)) == .future, "single before scheduled day")
        expect(single.status(on: today) == .focus, "single on scheduled day")
        expect(single.status(on: day(2026, 12, 8)) == .overdue, "single after scheduled day")

        let range = item("range", start: day(2026, 12, 5), due: day(2026, 12, 10))
        expect(range.status(on: day(2026, 12, 4)) == .future, "range before start")
        expect(range.status(on: day(2026, 12, 5)) == .focus, "range includes start")
        expect(range.status(on: day(2026, 12, 10)) == .focus, "range includes deadline")
        expect(range.status(on: day(2026, 12, 11)) == .overdue, "range expires the next day")

        let dueOnly = item("due-only", due: today)
        expect(dueOnly.kind == .single && dueOnly.status(on: today) == .focus, "native due-only reminder is single-day")
        expect(item("start-only", start: today).status(on: today) == .unscheduled, "start-only does not invent a deadline")
        expect(item("undated").status(on: today) == .unscheduled, "undated reminder remains available")
        let invalid = item("invalid", start: day(2026, 12, 8), due: today)
        expect(invalid.status(on: today) == .needsReview, "inverted dates require review")
        expect(item("done-invalid", start: day(2026, 12, 8), due: today, completed: true).status(on: today) == .completed, "completion takes precedence over dates")
        let old = item("old", start: day(2026, 12, 1), due: day(2026, 12, 3), completed: true)
        expect(old.status(on: today) == .completed, "completed past task is not overdue")
        let restored = item("old", start: old.start, due: old.due)
        expect(restored.status(on: today) == .overdue, "restoring completion reclassifies for today")

        let deadlineToday = item("urgent-range", start: day(2026, 12, 1), due: today)
        let earlierStart = item("early-start", start: day(2026, 12, 2), due: day(2026, 12, 9))
        let laterStart = item("late-start", start: day(2026, 12, 5), due: day(2026, 12, 9))
        let focused = ReminderRules.sorted([laterStart, range, deadlineToday, earlierStart, single], status: .focus)
        expect(focused.map(\.id) == ["single", "urgent-range", "early-start", "late-start", "range"], "single-day priority and deadline/start ordering")

        let equalOne = item("a", title: "同名", start: today, due: today)
        let equalTwo = item("b", title: "同名", start: today, due: today)
        expect(ReminderRules.sorted([equalTwo, equalOne], status: .focus).map(\.id) == ["a", "b"], "equal dates and titles have stable ID ordering")
        let nativeSame = item("a", title: "同名", due: today)
        expect(ReminderRules.sorted([equalTwo, nativeSame], status: .focus).map(\.id) == ["a", "b"], "missing and equal starts share the same effective day")

        let soon = item("soon", start: day(2026, 12, 8), due: day(2026, 12, 20))
        let later = item("later", start: day(2026, 12, 9), due: day(2026, 12, 9))
        expect(ReminderRules.sorted([later, soon], status: .future).map(\.id) == ["soon", "later"], "future tasks sort by start")
        let recentlyOverdue = item("recent", due: day(2026, 12, 6))
        let longOverdue = item("old", due: day(2026, 12, 1))
        expect(ReminderRules.sorted([longOverdue, recentlyOverdue], status: .overdue).map(\.id) == ["recent", "old"], "overdue tasks show nearest deadline first")

        let completion = Date(timeIntervalSince1970: 100)
        let doneNew = item("new", completed: true, completionDate: completion)
        let doneOld = item("old", completed: true, completionDate: completion.addingTimeInterval(-10))
        let doneUnknown = item("unknown", completed: true)
        expect(ReminderRules.sorted([doneUnknown, doneOld, doneNew], status: .completed).map(\.id) == ["new", "old", "unknown"], "completed tasks sort by completion date and tolerate nil")

        expect(Day(components: DateComponents(year: 2026, month: 2, day: 29)) == nil, "invalid leap date rejected")
        expect(Day(components: DateComponents(year: 2024, month: 2, day: 29)) != nil, "valid leap date accepted")
        expect(Day(components: DateComponents(year: 2026, month: 13, day: 1)) == nil, "invalid month rejected")
        expect(Day(components: DateComponents(year: 2026, month: 4, day: 31)) == nil, "overflowing day rejected")
        expect(Day(components: DateComponents(year: 2026, month: 4)) == nil, "partial date rejected")
        expect(day(2026, 12, 31) < day(2027, 1, 1), "year boundary comparison")
        expect(Day(today.date) == today, "local date picker round trip")
        expect(today.components.calendar?.identifier == .gregorian, "EventKit components are Gregorian")
        expect(today.components.timeZone == nil && today.components.hour == nil && today.components.minute == nil, "all-day components retain floating semantics")

        var east = DateComponents(year: 2026, month: 12, day: 7, hour: 23)
        east.timeZone = TimeZone(identifier: "Asia/Shanghai")
        var west = east
        west.timeZone = TimeZone(identifier: "America/Los_Angeles")
        expect(Day(components: east) == Day(components: west), "calendar days retain literal dates across time zones")

        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let newYear = day(2027, 1, 1)
        let mondayWeek = newYear.week(firstWeekday: 2)
        expect(mondayWeek.count == 7 && Set(mondayWeek).count == 7, "each agenda week has seven distinct days")
        expect(mondayWeek.first == day(2026, 12, 28) && mondayWeek.last == day(2027, 1, 3), "Monday week spans the year boundary")
        expect(newYear.week(firstWeekday: 1).first == day(2026, 12, 27), "agenda respects Sunday as first weekday")
        expect(newYear.adding(days: -7).adding(days: 7) == newYear, "paging back then forward restores the date")
        expect(day(2024, 2, 28).adding(days: 1) == day(2024, 2, 29), "agenda navigation includes leap day")
        let beforeDST = losAngeles.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))!
        let afterDST = losAngeles.date(byAdding: .day, value: 1, to: beforeDST)!
        expect(afterDST.timeIntervalSince(beforeDST) == 23 * 3600, "DST fixture crosses a 23-hour day")
        let dstStart = Day(components: losAngeles.dateComponents([.year, .month, .day], from: beforeDST))!
        let dstEnd = Day(components: losAngeles.dateComponents([.year, .month, .day], from: afterDST))!
        let dstTask = item("dst", start: dstStart, due: dstEnd)
        expect(dstTask.status(on: day(2026, 3, 7)) == .focus && dstTask.status(on: day(2026, 3, 8)) == .focus, "range includes both DST boundary days")
        expect(dstTask.status(on: day(2026, 3, 9)) == .overdue, "DST range expires by civil day")
        print("Passed \(checks) reminder rule checks.")
    }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Day {
        Day(components: DateComponents(year: year, month: month, day: day))!
    }

    private static func item(_ id: String, title: String? = nil, start: Day? = nil, due: Day? = nil,
                             completed: Bool = false, completionDate: Date? = nil) -> ReminderItem {
        ReminderItem(id: id, title: title ?? id, notes: "", calendarID: "test", start: start, due: due,
                     isCompleted: completed, completionDate: completionDate, hasRecurrence: false, hasTime: false)
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        guard condition() else { fatalError("Check failed: \(message)") }
    }
}
