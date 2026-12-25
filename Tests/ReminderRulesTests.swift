import Foundation

@main
struct ReminderRulesTests {
    private var checks = 0
    private var failures = 0

    static func main() {
        var tests = Self()
        let levels: [ReminderItem.Priority?] = [nil, .high, .high, .high, .high, .medium, .low, .low, .low, .low, nil]
        for (value, expected) in levels.enumerated() {
            let item = ReminderItem(id: "priority", title: "", priority: value)
            tests.check(item.priorityLevel == expected, "Priority value \(value)")
        }
        tests.check(FocusFilter.allCases == [.today, .inProgress, .overdue, .upcoming, .unscheduled, .completed, .all],
                    "Filter order and Command-1 through Command-7")
        tests.check(FocusFilter.overdue.symbolAlerts(count: 3), "Overdue symbol alerts with items")
        tests.check(!FocusFilter.overdue.symbolAlerts(count: 0), "Overdue symbol is plain when empty")
        tests.check(FocusFilter.allCases.filter { $0 != .overdue }.allSatisfy { !$0.symbolAlerts(count: 3) },
                    "Only Overdue symbol alerts")
        for zone in ["Asia/Shanghai", "America/Los_Angeles"] {
            tests.run(zone)
        }
        tests.checkFocusPeriods()
        tests.checkUnscheduledOrder()
        tests.checkRelativeDayDistances()
        tests.checkMidnightTransition()
        tests.checkCompletionTransitions()
        tests.checkPanelSize()
        tests.checkAllListFiltering()
        print("\(tests.checks) checks, \(tests.failures) failures")
        if tests.failures > 0 { exit(1) }
    }

    private mutating func check(_ passed: Bool, _ message: String, line: Int = #line) {
        checks += 1
        if !passed {
            failures += 1
            print("FAIL \(line) — \(message)")
        }
    }

    /// Floating civil dates do not depend on the zone. Los Angeles adds the March and November daylight saving shifts.
    private mutating func checkFocusPeriods() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        func day(_ month: Int, _ day: Int, year: Int = 2026, hour: Int? = nil) -> DateComponents {
            DateComponents(year: year, month: month, day: day, hour: hour)
        }
        func date(_ day: DateComponents) -> Date { calendar.date(from: day)! }
        func board(_ items: [ReminderItem], on day: DateComponents) -> FocusBoard {
            FocusBoard(items: items, now: date(day), calendar: calendar)
        }
        func item(_ id: String, _ due: DateComponents?, _ rules: [RepeatRule] = []) -> ReminderItem {
            ReminderItem(id: id, title: id, due: due, rules: rules)
        }
        let monthly = RepeatRule(frequency: .monthly)

        // Expected civil dates are independent of the focus period calculation under test.
        let cases: [(DateComponents, [RepeatRule], DateComponents)] = [
            (day(12, 31), [], day(12, 31)),
            (day(12, 31), [.init(frequency: .monthly, monthDays: [31])], day(12, 1)),
            (day(12, 31), [.init(frequency: .monthly, monthDays: [15, -1])], day(12, 16)),
            (day(12, 31), [.init(frequency: .yearly, monthDays: [-1], months: [3, 6, 9, 12])], day(10, 1)),
            (day(12, 31), [.init(frequency: .yearly, monthDays: [1, 15, 31], months: [12])], day(12, 16)),
            (day(2, 28), [.init(frequency: .yearly, interval: 2, monthDays: [-1], months: [2])], day(3, 1, year: 2024)),
            (day(12, 31), [.init(frequency: .yearly, monthDays: [-1])], day(12, 1)),
            (day(12, 25), [.init(frequency: .yearly, weekdays: [.init(day: 6)], months: [12], positions: [-1])],
             day(12, 27, year: 2025)),
            (day(12, 31), [.init(frequency: .yearly, weekdays: (2...6).map { .init(day: $0) }, positions: [-1])],
             day(1, 1)),
            (day(12, 25), [.init(frequency: .yearly, weekdays: [.init(day: 6, ordinal: -1)])], day(12, 27, year: 2025)),
            (day(12, 16), [.init(frequency: .weekly, interval: 2, weekdays: [.init(day: 2), .init(day: 4)])], day(12, 15)),
            (day(12, 14), [.init(frequency: .weekly, interval: 2, weekdays: [.init(day: 2), .init(day: 4)])], day(12, 3)),
            (day(2, 27), [.init(frequency: .monthly, weekdays: [.init(day: 6, ordinal: -1)])], day(1, 31)),
            (day(2, 27), [.init(frequency: .monthly, weekdays: (2...6).map { .init(day: $0) }, positions: [-1])], day(1, 31)),
            (day(12, 31), [monthly, .init(frequency: .weekly)], day(12, 25)),
            (day(12, 31), [monthly], day(12, 1)),
            (day(12, 15), [monthly], day(11, 16)),
            (day(2, 28), [monthly], day(2, 1)),
            (day(2, 29, year: 2024), [monthly], day(2, 1, year: 2024)),
            (day(3, 30), [monthly], day(3, 1)),
            (day(1, 31), [RepeatRule(frequency: .monthly, interval: 2)], day(12, 1, year: 2025)),
            (day(1, 1), [RepeatRule(frequency: .daily)], day(1, 1)),
            (day(1, 2), [RepeatRule(frequency: .daily, interval: 3)], day(12, 31, year: 2025)),
            (day(3, 12, hour: 9), [RepeatRule(frequency: .weekly)], day(3, 6)),
            (day(11, 5), [RepeatRule(frequency: .weekly)], day(10, 30)),
            (day(1, 10), [RepeatRule(frequency: .weekly, interval: 2)], day(12, 28, year: 2025)),
            (day(12, 31), [RepeatRule(frequency: .yearly)], day(1, 1)),
            (day(6, 20), [RepeatRule(frequency: .yearly, interval: 2)], day(6, 21, year: 2024)),
            (day(12, 31), [RepeatRule(frequency: .weekly, interval: 0)], day(12, 31))
        ]
        for (index, sample) in cases.enumerated() {
            let (due, rules, start) = sample
            let context = "Case \(index + 1) due \(due)"
            let record = [item("test", due, rules)]
            let previous = calendar.date(byAdding: .day, value: -1, to: date(start))!
            let before = FocusBoard(items: record, now: previous, calendar: calendar)
            check(before[.upcoming].count == 1 && before[.inProgress].isEmpty, "\(context) before")
            let first = board(record, on: start)
            check(first[.inProgress].first?.startDay == date(start) && first[.upcoming].isEmpty, "\(context) start")
        }

        // The deadline and the following day do not depend on the rule shape, so one repeating sample covers them.
        let record = [item("test", day(12, 31), [monthly])]
        let last = board(record, on: day(12, 31))
        check(last[.inProgress].count == 1 && last[.today].count == 1, "Repeating deadline")
        let after = board(record, on: day(1, 1, year: 2027))
        check(after[.overdue].count == 1 && after[.inProgress].isEmpty && after[.today].isEmpty, "Repeating after deadline")
    }

    private mutating func checkUnscheduledOrder() {
        let now = Date(timeIntervalSinceReferenceDate: 0)
        let items = [
            ReminderItem(id: "partial", title: "Task 10", due: DateComponents(hour: 9)),
            ReminderItem(id: "readonly", title: "Task 2", canComplete: false),
            ReminderItem(id: "editable", title: "Task 2"),
            ReminderItem(id: "older", title: "A", creationDate: now.addingTimeInterval(-120)),
            ReminderItem(id: "newer", title: "Z", due: DateComponents(year: 2026, month: 12),
                         rules: [.init(frequency: .monthly)], creationDate: now.addingTimeInterval(-60))
        ]
        let board = FocusBoard(items: items, now: now, calendar: Calendar(identifier: .gregorian))
        check(board[.unscheduled].map(\.id) == ["newer", "older", "editable", "readonly", "partial"],
              "Unscheduled: newest creation time first, missing times last, then natural title and ID")
    }

    private mutating func checkRelativeDayDistances() {
        let cases: [(Int, RelativeDayDistance, RelativeDayDistance)] = [
            (0, .days(0), .days(0)),
            (1, .days(-1), .days(1)),
            (16, .days(-16), .days(16)),
            (29, .days(-29), .days(29)),
            (30, .months(-1), .months(1)),
            (44, .months(-1), .months(1)),
            (45, .months(-2), .months(2)),
            (75, .months(-3), .months(3)),
            (344, .months(-11), .months(11)),
            (345, .years(-1), .years(1)),
            (548, .years(-1.5), .years(1.5)),
            (3652, .years(-10), .years(10))
        ]
        for (days, past, future) in cases {
            check(RelativeDayDistance(days: -days) == past, "Relative label for \(days) days ago")
            check(RelativeDayDistance(days: days) == future, "Relative label for \(days) days ahead")
        }
    }

    private mutating func checkCompletionTransitions() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        func day(_ month: Int, _ day: Int, year: Int = 2026, hour: Int? = nil) -> DateComponents {
            DateComponents(year: year, month: month, day: day, hour: hour)
        }
        let now = calendar.date(from: day(12, 15, hour: 10))!

        let editable = ReminderItem(id: "oneoff", title: "One-off", due: day(12, 15))
        let readOnly = ReminderItem(id: "readonly", title: "Read-only", due: day(12, 15), canComplete: false)
        check(editable.canComplete && !readOnly.canComplete, "Writable flag defaults true and preserves read-only")

        // Completing a one-off reminder moves it from Today/In Progress to Completed.
        var doneOneOff = editable
        doneOneOff.isCompleted = true
        doneOneOff.completionDate = now
        let afterOneOff = FocusBoard(items: [doneOneOff], now: now, calendar: calendar)
        check(afterOneOff[.today].isEmpty && afterOneOff[.inProgress].isEmpty &&
              afterOneOff[.completed].map(\.id) == ["oneoff"],
              "Completed one-off reminder leaves Today and In Progress for Completed")

        // All uses precise creation times across filters. Ties and missing dates retain input order.
        let recent = now.addingTimeInterval(-60)
        let older = now.addingTimeInterval(-120)
        var mixed = [
            ReminderItem(id: "today", title: "Today", due: day(12, 15), creationDate: older),
            ReminderItem(id: "z-missing", title: "Z", due: day(12, 14), canComplete: false),
            ReminderItem(id: "z-recent", title: "Z", due: day(12, 16), rules: [.init(frequency: .daily)],
                         creationDate: recent),
            ReminderItem(id: "done", title: "Done", isCompleted: true, completionDate: now,
                         creationDate: now.addingTimeInterval(-180)),
            ReminderItem(id: "a-recent", title: "A", creationDate: recent),
            ReminderItem(id: "a-missing", title: "A", isCompleted: true)
        ]
        let expectedBefore = ["z-recent", "a-recent", "today", "z-missing"]
        let expectedAfter = ["z-recent", "a-recent", "z-missing"]
        let before = FocusBoard(items: mixed, now: now, calendar: calendar)
        check(before[.all].map(\.id) == expectedBefore, "All Lists orders incomplete reminders once by creation time alone")
        mixed[0].isCompleted = true
        mixed[0].completionDate = now
        let after = FocusBoard(items: mixed, now: now, calendar: calendar)
        check(after[.all].map(\.id) == expectedAfter && after[.completed].contains { $0.id == "today" },
              "Completing a reminder removes it from All Lists and moves it to Completed")

        // Completing a repeating reminder produces a completed copy and advances the active record.
        let dailyCompleted = ReminderItem(id: "daily-done", title: "Daily", due: day(12, 15),
                                          isCompleted: true, completionDate: now)
        let dailyNext = ReminderItem(id: "daily", title: "Daily", due: day(12, 16),
                                     rules: [.init(frequency: .daily)])
        let afterDaily = FocusBoard(items: [dailyCompleted, dailyNext], now: now, calendar: calendar)
        check(afterDaily[.today].isEmpty && afterDaily[.inProgress].isEmpty &&
              afterDaily[.upcoming].map(\.id) == ["daily"] &&
              afterDaily[.completed].map(\.id) == ["daily-done"],
              "Daily repeat moves completed copy to Completed and next cycle to Not Started")

        // Completing an overdue weekly reminder moves the next cycle into In Progress.
        let overdueDone = ReminderItem(id: "weekly-done", title: "Weekly", due: day(12, 11),
                                       isCompleted: true, completionDate: now)
        let overdueNext = ReminderItem(id: "weekly", title: "Weekly", due: day(12, 18),
                                       rules: [.init(frequency: .weekly)])
        let afterOverdue = FocusBoard(items: [overdueDone, overdueNext], now: now, calendar: calendar)
        check(afterOverdue[.overdue].isEmpty &&
              afterOverdue[.inProgress].map(\.id) == ["weekly"] &&
              afterOverdue[.completed].map(\.id) == ["weekly-done"],
              "Overdue weekly repeat moves completed copy to Completed and next cycle to In Progress")
    }

    private mutating func checkMidnightTransition() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        // September 6 starts at 01:00, but September 7 starts at midnight.
        let due = DateComponents(year: 2026, month: 9, day: 13)
        let item = ReminderItem(id: "weekly", title: "Weekly", due: due, rules: [.init(frequency: .weekly)])
        let now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: 12))!
        let board = FocusBoard(items: [item], now: now, calendar: calendar)
        check(board[.inProgress].first?.startDay == board.today && board[.upcoming].isEmpty,
              "Focus starts on the first local day after a midnight daylight saving transition")
    }

    private mutating func run(_ zone: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        func day(_ month: Int, _ day: Int, year: Int = 2026, hour: Int? = nil) -> DateComponents {
            DateComponents(year: year, month: month, day: day, hour: hour)
        }
        func date(_ day: DateComponents) -> Date { calendar.date(from: day)! }
        func board(_ items: [ReminderItem], on day: DateComponents) -> FocusBoard {
            FocusBoard(items: items, now: date(day), calendar: calendar)
        }
        func item(_ id: String, _ due: DateComponents?, _ rules: [RepeatRule] = []) -> ReminderItem {
            ReminderItem(id: id, title: id, due: due, rules: rules)
        }

        // The example from issue #6, alongside one-off and already finished reminders.
        let monthly = RepeatRule(frequency: .monthly)
        let items = [
            item("monthly", day(12, 31), [monthly]), item("once", day(12, 31)),
            item("undated", nil), item("undated repeat", nil, [monthly]),
            item("all day", day(12, 15)), item("late", day(12, 15, hour: 22)),
            item("early", day(12, 15, hour: 8)), item("last", day(12, 14)), item("first", day(12, 13)),
            item("future", day(12, 19)), item("next month", day(1, 31, year: 2027), [monthly]),
            ReminderItem(id: "unknown", title: "A", isCompleted: true),
            ReminderItem(id: "older", title: "B", due: day(12, 15), isCompleted: true, completionDate: date(day(12, 9))),
            ReminderItem(id: "newer", title: "C", isCompleted: true, completionDate: date(day(12, 10)))
        ]
        let today = board(items, on: day(12, 15, hour: 12))
        check(today[.today].map(\.item.id) == ["early", "late", "all day"], "\(zone) due today, timed first")
        check(today[.inProgress].map(\.item.id) == ["early", "late", "all day", "monthly"], "\(zone) focus includes today")
        check(today[.upcoming].map(\.item.id) == ["future", "once", "next month"], "\(zone) not started")
        check(today[.overdue].map(\.item.id) == ["first", "last"], "\(zone) past days only")
        check(today[.completed].map(\.item.id) == ["newer", "older", "unknown"], "\(zone) newest completion first")
        check(today[.unscheduled].map(\.id) == ["undated", "undated repeat"],
              "\(zone) undated reminders with or without recurrence")
        let tomorrow = board(items, on: day(12, 16))
        check(tomorrow[.overdue].map(\.item.id) == ["first", "last", "early", "late", "all day"], "\(zone) midnight")

        // Floating dates stay local. An absolute time can cross midnight in either direction.
        var absolute = day(12, 15, hour: zone == "Asia/Shanghai" ? 18 : 2)
        absolute.timeZone = TimeZone(secondsFromGMT: 0)!
        var allDay = day(12, 15)
        allDay.timeZone = absolute.timeZone
        let zoned = board([item("instant", absolute), item("local", allDay)], on: day(12, 15))
        check(zoned[.today].map(\.item.id) == ["local"], "\(zone) all-day date")
        let shifted = zone == "Asia/Shanghai" ? zoned[.upcoming] : zoned[.overdue]
        check(shifted.map(\.item.id) == ["instant"], "\(zone) timed deadline")

        // Creation is an instant, but a one-off reminder gets the entire local day.
        var created = day(12, 15, hour: 18)
        created.timeZone = absolute.timeZone
        let firstDay = zone == "Asia/Shanghai" ? 16 : 15
        let once = ReminderItem(id: "once", title: "Once", due: day(12, 31), creationDate: date(created))
        let before = board([once], on: day(12, firstDay - 1))
        check(before[.upcoming].count == 1 && before[.inProgress].isEmpty, "\(zone) before creation day")
        let first = board([once], on: day(12, firstDay))
        check(first[.inProgress].first?.startDay == date(day(12, firstDay)) && first[.today].isEmpty,
              "\(zone) local creation day")
        let deadline = board([once], on: day(12, 31, hour: 23))
        check(deadline[.today].count == 1 && deadline[.inProgress].count == 1, "\(zone) one-off deadline")
        check(board([once], on: day(1, 1, year: 2027))[.overdue].count == 1, "\(zone) one-off overdue")
        var moved = once
        moved.due = day(12, 10)
        check(board([moved], on: day(12, 10))[.today].first?.startDay == date(day(12, 10)),
              "\(zone) deadline precedes creation")
        moved.due = day(12, firstDay)
        check(board([moved], on: day(12, firstDay))[.today].count == 1, "\(zone) created on deadline")

        func filters(for item: ReminderItem) -> [FocusFilter] {
            let snapshot = board([item], on: day(12, 31))
            return FocusFilter.allCases.filter { !snapshot[$0].isEmpty }
        }
        moved.due = nil
        check(filters(for: moved) == [.unscheduled, .all], "\(zone) removing a deadline leaves no focus period")
        moved.due = day(12, 31)
        check(filters(for: moved) == [.today, .inProgress, .all], "\(zone) assigning an all-day deadline restores focus")
        moved.due = nil
        moved.isCompleted = true
        check(filters(for: moved) == [.completed], "\(zone) completion takes precedence and leaves All Lists")

        var repeating = once
        repeating.rules = [.init(frequency: .weekly)]
        check(board([repeating], on: day(12, 20))[.upcoming].first?.startDay == date(day(12, 25)),
              "\(zone) recurrence overrides creation")

        // Mon/Wed 18:00 UTC becomes Tue/Thu 02:00 in Shanghai.
        var wednesday = day(12, 16, hour: 18)
        wednesday.timeZone = absolute.timeZone
        let rule = RepeatRule(frequency: .weekly, weekdays: [.init(day: 2), .init(day: 4)])
        let weekly = board([item("week", wednesday, [rule])], on: day(12, firstDay))
        check(weekly[.inProgress].first?.startDay == date(day(12, firstDay)) &&
              weekly[.inProgress].first?.dueDay == date(day(12, firstDay + 1)), "\(zone) zoned recurrence")
    }

    private mutating func checkPanelSize() {
        check(PanelSize.clampedWidth(available: nil) == 600, "Default width without screen bounds")
        check(PanelSize.clampedWidth(available: 1200) == 600, "Default width capped at 600")
        check(PanelSize.clampedWidth(available: 480) == 480, "Width clamps to narrower screen")

        check(PanelSize.clampedHeight(preferred: nil, available: 900) == 500, "Default height is 500")
        check(PanelSize.clampedHeight(preferred: 640, available: 900) == 640, "Preferred height preserved within bounds")
        check(PanelSize.clampedHeight(preferred: 200, available: 900) == 360, "Height clamps to minimum 360")
        check(PanelSize.clampedHeight(preferred: 1200, available: 780) == 780, "Height clamps to available screen height")
        check(PanelSize.clampedHeight(preferred: 500, available: 300) == 300, "Tiny screen clamps below minimum")
        check(PanelSize.clampedHeight(preferred: 0, available: 900) == 500, "Zero height falls back to default")
        check(PanelSize.clampedHeight(preferred: .nan, available: 900) == 500, "NaN height falls back to default")

        check(PanelSize.clampedSidebarWidth(preferred: nil, panelWidth: 600) == 184, "Default sidebar width is 184")
        check(PanelSize.clampedSidebarWidth(preferred: 240, panelWidth: 600) == 240, "Preferred sidebar width preserved within bounds")
        check(PanelSize.clampedSidebarWidth(preferred: 100, panelWidth: 600) == 176, "Sidebar width clamps to minimum 176")
        check(PanelSize.clampedSidebarWidth(preferred: 400, panelWidth: 600) == 280, "Sidebar width clamps to maximum 280")
        check(PanelSize.clampedSidebarWidth(preferred: 260, panelWidth: 480) == 180, "Sidebar width leaves room for content pane")
        check(PanelSize.clampedSidebarWidth(preferred: 0, panelWidth: 600) == 184, "Zero sidebar width falls back to default")
        check(PanelSize.clampedSidebarWidth(preferred: .infinity, panelWidth: 600) == 184, "Non-finite sidebar width falls back to default")
    }

    private mutating func checkAllListFiltering() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        let recent = now.addingTimeInterval(-60)
        let older = now.addingTimeInterval(-120)

        let lists = [
            ReminderList(id: "local-work", title: "Work", account: "", color: (0.1, 0.5, 1.0)),
            ReminderList(id: "icloud-work", title: "Work", account: "iCloud", color: (0.2, 0.7, 0.4)),
            ReminderList(id: "empty-list", title: "Empty", account: "", color: nil)
        ]
        let items = [
            ReminderItem(id: "w-older", title: "Older work", due: DateComponents(year: 2026, month: 12, day: 15),
                         creationDate: older, list: "Work", listID: "local-work"),
            ReminderItem(id: "w-done", title: "Done work", isCompleted: true, completionDate: now,
                         creationDate: recent, list: "Work", listID: "local-work"),
            ReminderItem(id: "w-missing", title: "No date", list: "Work", listID: "local-work"),
            ReminderItem(id: "ic-1", title: "Cloud work", creationDate: recent, list: "Work", account: "iCloud",
                         listID: "icloud-work")
        ]

        let board = FocusBoard(items: items, lists: lists, now: now, calendar: calendar)
        check(board.lists.map(\.id) == ["local-work", "icloud-work", "empty-list"],
              "Lists preserve order and include empty lists")
        check(board[.list("local-work")].map(\.id) == ["w-older", "w-missing"],
              "List view excludes completed items and matches All Lists creation-time ordering")
        check(board[.list("icloud-work")].map(\.id) == ["ic-1"],
              "Same-named lists across accounts stay distinct by listID")
        check(board[.list("empty-list")].isEmpty, "Empty list shows zero entries")
        check(board.lists.reduce(0) { $0 + board.entries(inList: $1.id).count } == board[.all].count,
              "List counts sum to All")
        check(board.displayTitle(for: lists[0]) == "Work", "Local duplicate list keeps plain title")
        check(board.displayTitle(for: lists[1]) == "Work · iCloud", "Account disambiguates duplicate list titles")
        check(board.displayTitle(for: lists[2]) == "Empty", "Unique list title stays plain")
        check(SidebarSelection.list("local-work").effectiveFilter == .all,
              "List selection shares All presentation semantics")
        check(SidebarSelection.filter(.inProgress).effectiveFilter == .inProgress,
              "Filter selection preserves its filter")
        check(board.resolvedSelection(for: .list("local-work")) == .list("local-work"),
              "Existing list selection stays active")
        check(board.resolvedSelection(for: .list("deleted")) == .filter(.all),
              "Deleted list falls back to All")
        check(board[.today].map(\.id) == ["w-older"] && board[.completed].map(\.id) == ["w-done"],
              "Other focus filters are unaffected by lists")
    }
}
