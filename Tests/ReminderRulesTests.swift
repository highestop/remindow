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
        let focused = ReminderRules.byDeadline([laterStart, range, deadlineToday, earlierStart, single])
        expect(focused.map(\.id) == ["urgent-range", "single", "early-start", "late-start", "range"], "focused tasks sort by deadline, then effective start")

        let equalOne = item("a", title: "同名", start: today, due: today)
        let equalTwo = item("b", title: "同名", start: today, due: today)
        expect(ReminderRules.byDeadline([equalTwo, equalOne]).map(\.id) == ["a", "b"], "equal dates and titles have stable ID ordering")
        let nativeSame = item("a", title: "同名", due: today)
        expect(ReminderRules.byDeadline([equalTwo, nativeSame]).map(\.id) == ["a", "b"], "missing and equal starts share the same effective day")

        let soon = item("soon", start: day(2026, 12, 8), due: day(2026, 12, 20))
        let later = item("later", start: day(2026, 12, 9), due: day(2026, 12, 9))
        expect(ReminderRules.byDeadline([later, soon]).map(\.id) == ["later", "soon"], "future tasks sort by deadline before start")
        let recentlyOverdue = item("recent", due: day(2026, 12, 6))
        let longOverdue = item("old", due: day(2026, 12, 1))
        expect(ReminderRules.byDeadline([longOverdue, recentlyOverdue]).map(\.id) == ["old", "recent"], "overdue tasks show earliest deadline first")

        let sample = [single, range, soon, dueOnly, longOverdue, old, invalid, item("undated")]
        expect(sample.filter { FocusLens.today.matches($0, on: today) }.map(\.id) == ["single", "due-only", "invalid"], "day matches the recorded due day of every unfinished task")
        expect(sample.filter { FocusLens.current.matches($0, on: today) }.map(\.id) == ["single", "range", "due-only"], "current includes today's singles and active ranges")
        expect(sample.filter { FocusLens.upcoming.matches($0, on: today) }.map(\.id) == ["soon"], "upcoming uses effective start")
        expect(sample.filter { FocusLens.overdue.matches($0, on: today) }.map(\.id) == ["old"], "overdue excludes completed and invalid reminders")
        expect(!FocusLens.today.matches(single, on: today.adding(days: 1)), "selecting another day changes the day list")
        expect(!FocusLens.today.matches(range, on: today), "ongoing range is absent before its deadline")
        expect(FocusLens.today.matches(range, on: range.due!), "ongoing range enters day on its deadline")
        expect(FocusLens.current.matches(range, on: range.due!), "active range includes its deadline")
        expect(!FocusLens.today.matches(old, on: old.due!), "completed items stay out of the day lens on their deadline")
        expect(!FocusLens.today.matches(item("start-only", start: today), on: today), "a start date alone never counts as a deadline")
        expect(ReminderRules.forManagement(sample).count == sample.count, "full list preserves all dates, undated and completed entries")
        expect(ReminderRules.byDeadline(sample).last?.id == "undated", "full list puts reminders without deadlines last")

        let early = ReminderTime(components: DateComponents(hour: 8, minute: 30, second: 12))!
        let laterTime = ReminderTime(components: DateComponents(hour: 16, minute: 0))!
        let midnight = ReminderTime(components: DateComponents(hour: 0))!
        expect(midnight.display == "00:00" && early.display == "08:30:12", "midnight and nonzero seconds display unambiguously")
        expect(ReminderTime(components: today.components) == nil, "all-day reminders have no synthetic clock time")
        expect(ReminderTime(components: DateComponents(hour: 24)) == nil, "invalid clock components rejected")
        let morningItem = item("morning", start: today, due: today, dueTime: early)
        let afternoonItem = item("afternoon", start: today.adding(days: -2), due: today, dueTime: laterTime)
        let midnightItem = item("midnight", due: today, dueTime: midnight)
        let deadlines = ReminderRules.byDeadline([single, afternoonItem, morningItem, longOverdue, midnightItem])
        expect(deadlines.map(\.id) == ["old", "midnight", "morning", "afternoon", "single"], "timed deadlines come first on their own day in wall-clock order")

        var tokyo = item("z-tokyo", due: today, dueTime: ReminderTime(components: DateComponents(hour: 15)))
        tokyo.dueTimeZone = TimeZone(identifier: "Asia/Tokyo")
        var paris = item("a-paris", due: today, dueTime: ReminderTime(components: DateComponents(hour: 10)))
        paris.dueTimeZone = TimeZone(identifier: "Europe/Paris")
        expect(ReminderRules.byDeadline([paris, tokyo]).map(\.id) == ["z-tokyo", "a-paris"], "earlier instant wins across zones on the same civil day")
        expect(FocusLens.today.matches(tokyo, on: today) && FocusLens.today.matches(paris, on: today), "time zones preserve recorded civil day membership")
        var explicitLocal = morningItem
        explicitLocal.dueTimeZone = .current
        expect(explicitLocal.deadlineInstant == morningItem.deadlineInstant, "floating deadlines use the local zone for clock-time comparison")

        func list(_ id: String, sourceID: String?, writable: Bool = true) -> ReminderList {
            ReminderList(id: id, title: id, sourceTitle: "iCloud", colorHex: "#FFFFFF",
                         isWritable: writable, isImmutable: false, sourceID: sourceID)
        }
        let originalList = list("from", sourceID: "account-a")
        expect(list("to", sourceID: "account-a").canReceive(from: originalList), "move accepts another writable list in the same account")
        expect(!list("to", sourceID: "account-b").canReceive(from: originalList), "distinct accounts with identical display names cannot move")
        expect(!list("to", sourceID: "account-a", writable: false).canReceive(from: originalList), "read-only destination never accepts a move")
        expect(list("to", sourceID: "account-b").canReceive(from: nil), "new reminders may target any writable account")

        let completion = Date(timeIntervalSince1970: 100)
        let doneNew = item("new", completed: true, completionDate: completion)
        let doneOld = item("old", completed: true, completionDate: completion.addingTimeInterval(-10))
        let doneUnknown = item("unknown", completed: true)
        expect(ReminderRules.forManagement([doneUnknown, doneOld, doneNew, single]).map(\.id) == ["single", "new", "old", "unknown"], "management keeps unfinished first then sorts titles independently of time")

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
                             completed: Bool = false, completionDate: Date? = nil, dueTime: ReminderTime? = nil) -> ReminderItem {
        ReminderItem(id: id, title: title ?? id, notes: "", calendarID: "test", start: start, due: due,
                     isCompleted: completed, completionDate: completionDate, hasRecurrence: false, hasTime: dueTime != nil, dueTime: dueTime)
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        guard condition() else { fatalError("Check failed: \(message)") }
    }
}
