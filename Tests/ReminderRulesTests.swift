import Foundation

/// Standalone checks for status, sorting, and date text rules. See AGENTS.md for the command.
@main
struct ReminderRulesTests {
    nonisolated(unsafe) static var total = 0
    nonisolated(unsafe) static var failures: [String] = []

    static func expect(_ condition: Bool, _ name: String, line: Int = #line) {
        total += 1
        if !condition { failures.append("\(name) (line \(line))") }
    }

    static func main() {
        expect(SmartList.allCases == [.today, .inProgress, .upcoming, .overdue, .completed, .all],
               "sidebar order ends with Completed and All")
        for zone in ["Asia/Shanghai", "America/Los_Angeles"] {
            run(zone: TimeZone(identifier: zone)!)
        }
        if failures.isEmpty {
            print("All \(total) assertions passed.")
            exit(0)
        }
        print("\(failures.count) of \(total) assertions failed:")
        failures.forEach { print("  - \($0)") }
        exit(1)
    }

    static func run(zone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let tag = zone.identifier

        func day(_ d: Int, _ hour: Int? = nil, _ minute: Int = 0) -> DateComponents {
            var parts = DateComponents(year: 2026, month: 12, day: d)
            if let hour { parts.hour = hour; parts.minute = minute }
            return parts
        }
        func at(_ d: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: hour, minute: minute, second: second))!
        }
        func span(_ start: DateComponents?, _ due: DateComponents?) -> ReminderSpan? {
            ReminderRules.span(for: ReminderSchedule(start: start, due: due), calendar: calendar)
        }
        func item(_ id: String, _ start: DateComponents?, _ due: DateComponents?, completed: Bool = false,
                  completion: Date? = nil, created: Date? = nil) -> ReminderItem {
            ReminderItem(id: id, listID: "L", title: id, schedule: ReminderSchedule(start: start, due: due),
                         isCompleted: completed, completionDate: completion, creationDate: created)
        }
        func lists(_ item: ReminderItem, now: Date) -> Set<SmartList> {
            Set(SmartList.allCases.filter { ReminderRules.matches(item, smartList: $0, now: now, calendar: calendar) })
        }
        let now = at(14, 10)

        // Spans
        let dueOnly = span(nil, day(14))
        expect(dueOnly?.start == at(14) && dueOnly?.end == at(15), "\(tag): date-only due spans its whole day")
        let timedDue = span(nil, day(14, 18))
        expect(timedDue?.start == at(14) && timedDue?.end == at(14, 18, 1), "\(tag): timed due starts at the beginning of its day and includes its minute")
        let startOnly = span(day(16, 9), nil)
        expect(startOnly?.start == at(16, 9) && startOnly?.end == at(17), "\(tag): start without due ends with the start day")
        let mixed = span(day(14, 9), day(15))
        expect(mixed?.start == at(14, 9) && mixed?.end == at(16), "\(tag): timed start with date-only due")
        expect(mixed?.startDay == at(14) && mixed?.endDay == at(15), "\(tag): span days")
        expect(span(nil, nil) == nil, "\(tag): no dates means no span")

        // Phases and boundaries
        expect(ReminderRules.phase(of: span(day(13), day(15))!, now: now) == .inProgress, "\(tag): inside the span is in progress")
        expect(ReminderRules.phase(of: span(day(15), day(16))!, now: now) == .upcoming, "\(tag): before the start is upcoming")
        expect(ReminderRules.phase(of: span(day(10), day(13))!, now: now) == .overdue, "\(tag): after the end is overdue")
        let evening = span(day(14, 9), day(14, 18))!
        expect(ReminderRules.phase(of: evening, now: at(14, 9)) == .inProgress, "\(tag): the start minute is in progress")
        expect(ReminderRules.phase(of: evening, now: at(14, 8, 59, 59)) == .upcoming, "\(tag): just before the start is upcoming")
        expect(ReminderRules.phase(of: evening, now: at(14, 18, 0, 59)) == .inProgress, "\(tag): the due minute is in progress")
        expect(ReminderRules.phase(of: evening, now: at(14, 18, 1)) == .overdue, "\(tag): after the due minute is overdue")
        expect(ReminderRules.phase(of: dueOnly!, now: at(14, 23, 59, 59)) == .inProgress, "\(tag): a date-only due lasts until midnight")
        expect(ReminderRules.phase(of: dueOnly!, now: at(15)) == .overdue, "\(tag): a date-only due is overdue at midnight")
        let moved = ReminderRules.systemSchedule(start: day(20), due: day(16), calendar: calendar)
        expect(moved.start == day(16) && moved.due == day(16), "\(tag): an earlier deadline keeps its calendar day")
        let reversed = ReminderRules.systemSchedule(start: day(17, 9), due: day(14, 10), calendar: calendar)
        let corrected = ReminderRules.span(for: reversed, calendar: calendar)!
        expect(corrected.start == at(14, 9) && corrected.end == at(14, 10, 1), "\(tag): a moved timed deadline keeps one hour of lead time")
        expect(lists(item("moved", reversed.start, reversed.due), now: now) == [.all, .today, .inProgress],
               "\(tag): display, date order and membership use the corrected range")
        let earlyDeadline = ReminderRules.systemSchedule(start: day(17, 9), due: day(14, 0, 15), calendar: calendar)
        expect(ReminderRules.span(for: earlyDeadline, calendar: calendar)?.start == at(13, 23, 15), "\(tag): lead can cross midnight")
        expect(ReminderRules.systemSchedule(start: day(17), due: day(14, 9), calendar: calendar).start == day(14),
               "\(tag): reversed mixed range uses the due day")

        // Today
        expect(ReminderRules.isToday(evening, now: now, calendar: calendar), "\(tag): start and end today is Today")
        expect(ReminderRules.isToday(dueOnly!, now: now, calendar: calendar), "\(tag): due today without a start is Today")
        expect(!ReminderRules.isToday(span(day(13), day(14))!, now: now, calendar: calendar), "\(tag): started yesterday is not Today")
        expect(!ReminderRules.isToday(span(day(14), day(15))!, now: now, calendar: calendar), "\(tag): ending tomorrow is not Today")

        // Smart-list membership
        expect(lists(item("a", day(14, 9), day(14, 18)), now: now) == [.today, .inProgress, .all], "\(tag): today's running reminder")
        expect(lists(item("b", day(14, 15), day(14, 18)), now: now) == [.today, .upcoming, .all], "\(tag): later today is Today and not started")
        expect(lists(item("c", day(14, 8), day(14, 9)), now: now) == [.today, .overdue, .all], "\(tag): earlier today is Today and overdue")
        expect(lists(item("d", day(10), day(20)), now: now) == [.inProgress, .all], "\(tag): long running reminder")
        expect(lists(item("e", nil, nil), now: now) == [.all], "\(tag): undated incomplete reminders appear only in All")
        expect(lists(item("f", nil, day(12), completed: true), now: now) == [.completed], "\(tag): completed reminders leave active smart lists")
        expect(ReminderRules.matches(item("g", nil, day(14), completed: true), smartList: .today, now: now, calendar: calendar, ignoringCompletion: true),
               "\(tag): a just-completed reminder can stay in place")
        expect(ReminderRules.matches(item("h", nil, nil, completed: true), smartList: .all, now: now, calendar: calendar, ignoringCompletion: true),
               "\(tag): a just-completed undated reminder stays in place in All")

        // Sorting: dates first (endDay -> startDay), then times (end -> start), dated before undated
        let early = item("early", nil, day(14, 9))
        let late = item("late", nil, day(14, 17))
        let allDay = item("allDay", nil, day(14))
        let sortedToday = ReminderRules.sorted([allDay, late, early], for: .today, calendar: calendar).map(\.id)
        expect(sortedToday == ["early", "late", "allDay"], "\(tag): earliest end first, timed before date-only on the same day")
        // Earlier end day always wins across all active smart lists, including Not Started.
        let soonStartLateEnd = item("soonStartLateEnd", day(15), day(30))
        let laterStartEarlyEnd = item("laterStartEarlyEnd", day(16), day(17))
        expect(ReminderRules.sorted([soonStartLateEnd, laterStartEarlyEnd], for: .upcoming, calendar: calendar).map(\.id) == ["laterStartEarlyEnd", "soonStartLateEnd"],
               "\(tag): upcoming prefers earlier end date")
        expect(ReminderRules.sorted([soonStartLateEnd, laterStartEarlyEnd], for: .inProgress, calendar: calendar).map(\.id) == ["laterStartEarlyEnd", "soonStartLateEnd"],
               "\(tag): in progress prefers earlier end date")
        // Same end day: earlier start day wins BEFORE comparing end times (dates first, then times).
        let startedYesterdayEndsLate = item("startedYesterday", day(13), day(14, 20))
        let startedTodayEndsEarly = item("startedToday", day(14, 9), day(14, 10))
        expect(ReminderRules.sorted([startedTodayEndsEarly, startedYesterdayEndsLate], for: .inProgress, calendar: calendar).map(\.id) == ["startedYesterday", "startedToday"],
               "\(tag): same end day compares start day before end time")
        // Same end day & same start day & same end time: earlier start time wins.
        let start9End18 = item("start9", day(14, 9), day(14, 18))
        let start14End18 = item("start14", day(14, 14), day(14, 18))
        expect(ReminderRules.sorted([start14End18, start9End18], for: .today, calendar: calendar).map(\.id) == ["start9", "start14"],
               "\(tag): same end time compares start time")
        // All smart list: dated items sorted by date-then-time, undated items follow in creation order.
        let undated1 = item("undated1", nil, nil, created: at(1))
        let undated2 = item("undated2", nil, nil, created: at(2))
        expect(ReminderRules.sorted([undated2, late, undated1, early], for: .all, calendar: calendar).map(\.id) == ["early", "late", "undated1", "undated2"],
               "\(tag): All puts dated items first by end/start, then undated by creation order")
        let tieB = ReminderItem(id: "2", listID: "L", title: "Banana", schedule: ReminderSchedule(due: day(14)))
        let tieA = ReminderItem(id: "1", listID: "L", title: "apple", schedule: ReminderSchedule(due: day(14)))
        expect(ReminderRules.sorted([tieB, tieA], for: .today, calendar: calendar).map(\.id) == ["1", "2"], "\(tag): ties sort by title")
        let doneOld = item("old", nil, nil, completed: true, completion: at(1))
        let doneNew = item("new", nil, nil, completed: true, completion: at(10))
        expect(ReminderRules.sorted([doneOld, doneNew], for: .completed, calendar: calendar).map(\.id) == ["new", "old"], "\(tag): completed newest first")
        let first = item("first", nil, nil, created: at(1))
        let second = item("second", nil, nil, created: at(2))
        expect(ReminderRules.sortedForList([doneNew, second, first]).map(\.id) == ["first", "second", "new"], "\(tag): lists keep creation order with completed last")

        // Time zones and component handling
        var shanghai = calendar
        shanghai.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let start = ReminderRules.forStorage(day(14, 9), calendar: shanghai)!
        let end = ReminderRules.forStorage(day(14, 17), calendar: shanghai)!
        expect(start.hour == 9 && start.minute == 0 && (start.second ?? 0) == 0, "\(tag): no seconds added")
        expect(ReminderRules.forStorage(start, calendar: tokyo) == start, "\(tag): preserve explicit zones")
        expect(ReminderRules.forStorage(day(14), calendar: tokyo) == day(14), "\(tag): all-day dates stay floating")
        let remote = ReminderRules.systemSchedule(start: start, due: end, calendar: tokyo)
        let interval = ReminderRules.span(for: remote, calendar: tokyo)!
        expect(interval.start == shanghai.date(from: day(14, 9)) && tokyo.component(.hour, from: interval.start) == 10,
               "\(tag): Shanghai 09:00 is Tokyo 10:00")
        expect(ReminderRules.span(for: remote, calendar: calendar)?.end == interval.end, "\(tag): same end instant")
        expect(ReminderRules.systemSchedule(start: day(14, 1), due: nil, calendar: calendar).start == day(14, 1),
               "\(tag): never guess the zone of a floating start")
        var newYork = DateComponents(year: 2026, month: 12, day: 14, hour: 9, minute: 0)
        newYork.timeZone = TimeZone(identifier: "America/New_York")
        let resolved = ReminderRules.date(from: newYork, calendar: calendar)
        expect(resolved == ISO8601DateFormatter().date(from: "2026-12-14T14:00:00Z"), "\(tag): timed components use their own zone")
        var extra = day(14, 9)
        extra.calendar = calendar
        extra.second = 0
        expect(ReminderRules.sameValue(extra, day(14, 9)), "\(tag): comparison ignores extra components")
        expect(ReminderRules.sameValue(day(14), day(14, 0)), "\(tag): date-only matches midnight, as EventKit stores it")
        expect(!ReminderRules.sameValue(day(14), day(14, 9)), "\(tag): date-only differs from a daytime value")
        expect(ReminderRules.normalizedStart(day(13, 0), due: day(14)) == day(13), "\(tag): a midnight start reads as date-only")
        expect(ReminderRules.normalizedStart(day(13, 9), due: day(14)) == day(13, 9), "\(tag): other start times stay")
        expect(ReminderRules.normalizedStart(day(14, 19), due: day(14, 19)) == nil, "\(tag): a start equal to the due date counts as no start")
        expect(ReminderRules.normalizedStart(day(14, 0), due: day(14)) == nil, "\(tag): the implicit midnight start of a date-only due counts as no start")
        let built = ReminderRules.components(for: at(14, 9, 30), includesTime: true, timeZone: zone, calendar: calendar)
        expect(built.hour == 9 && built.minute == 30 && built.timeZone == zone, "\(tag): building timed components")
        let builtDay = ReminderRules.components(for: at(14, 9, 30), includesTime: false, timeZone: nil, calendar: calendar)
        expect(builtDay.hour == nil && builtDay.day == 14 && builtDay.timeZone == nil, "\(tag): building date-only components")

        // Priority and search
        expect(ReminderPriority(storedValue: 1) == .high && ReminderPriority(storedValue: 5) == .medium
               && ReminderPriority(storedValue: 9) == .low && ReminderPriority(storedValue: 0) == .none, "\(tag): priority buckets")
        var searchable = item("s", nil, nil)
        searchable.notes = "Call the Café"
        expect(ReminderRules.matches(searchable, search: "cafe"), "\(tag): search ignores case and accents in notes")
        expect(!ReminderRules.matches(searchable, search: "bank"), "\(tag): search misses")

        // Date text
        let formatter = ReminderDateText(calendar: calendar, locale: Locale(identifier: "en_US"))
        // ICU uses a narrow no-break space before AM and PM.
        func text(_ schedule: ReminderSchedule) -> String? {
            formatter.describe(schedule, now: now)?.replacingOccurrences(of: "\u{202F}", with: " ")
        }
        expect(text(ReminderSchedule(due: day(14))) == "Today", "\(tag): date-only due today")
        expect(text(ReminderSchedule(due: day(15, 18))) == "Tomorrow, 6:00 PM", "\(tag): timed due tomorrow")
        expect(text(ReminderSchedule(start: day(14, 9), due: day(14, 18))) == "Today, 9:00 AM – 6:00 PM", "\(tag): same-day range")
        expect(text(ReminderSchedule(start: day(12), due: day(16))) == "12/12/26 – 12/16/26", "\(tag): multi-day range")
        expect(text(ReminderSchedule(start: day(16))) == "Starts 12/16/26", "\(tag): start only")
        expect(text(ReminderSchedule()) == nil, "\(tag): no dates")
        var todayList = formatter
        todayList.omitToday = true
        expect(todayList.describe(ReminderSchedule(start: day(14, 9), due: day(14, 18)), now: now)?
            .replacingOccurrences(of: "\u{202F}", with: " ") == "9:00 AM – 6:00 PM", "\(tag): Today list shows only times")
        expect(todayList.describe(ReminderSchedule(due: day(14)), now: now) == nil, "\(tag): Today list hides an all-day date")
    }
}
