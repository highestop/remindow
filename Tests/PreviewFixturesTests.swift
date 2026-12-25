import Foundation

@main
struct PreviewFixturesTests {
    static func main() {
        checkData()
        checkReadMembership()
        checkFilters()
        checkZoneShift()
        checkLists()
        print("PASS — 37 fixtures, 7 ordered filters, a zone shift and matching Chinese samples")
    }

    private static let ids = (1...37).map { String(format: "%02d", $0) }

    /// Sample data does not depend on the zone. Chinese only translates titles and list names.
    private static func checkData() {
        let calendar = Calendar(identifier: .gregorian)
        let now = PreviewFixtures.referenceDate(in: calendar)
        let items = PreviewFixtures.items(chinese: false, calendar: calendar)
        check(items.map(\.id).sorted() == ids, "Expected 01–37 once each, got \(items.map(\.id).sorted())")
        check(Set(items.map(\.list)).count == 4, "Four sample lists")
        check(items.allSatisfy { ($0.creationDate ?? .distantFuture) < now && $0.account.isEmpty },
              "Local samples must exist before the demo starts")
        check(items.filter { !$0.isCompleted }.allSatisfy { $0.alarms.isEmpty }, "No active example alarms")
        let variants = PreviewFixtures.items(chinese: false, calendar: calendar, edgeCases: true)
        check(variants.map(\.id) == items.map(\.id), "Metadata variants keep the same sample IDs")
        check(variants.contains { $0.creationDate == nil } && variants.contains { !$0.account.isEmpty } &&
              variants.contains { $0.location != nil }, "Missing dates, account labels and locations")
        let multiple = variants.first { $0.id == "01" }
        check(multiple?.rules.count == 2 && items.first { $0.id == "01" }?.rules.isEmpty == true,
              "Multiple rules appear only in the edge-case demo")

        let chinese = PreviewFixtures.items(chinese: true, calendar: calendar)
        for (english, translated) in zip(items, chinese) {
            check(english.id == translated.id && english.due == translated.due && english.rules.count == translated.rules.count &&
                  english.isCompleted == translated.isCompleted && english.creationDate == translated.creationDate,
                  "Chinese sample \(english.id) differs only in text")
        }
        check(chinese.count == items.count, "Chinese sample count")
        for item in items + chinese {
            check(String(item.title.prefix(while: { $0.isNumber })) == item.id, "Title number for \(item.id)")
        }
    }

    private static func checkFilters() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let now = PreviewFixtures.referenceDate(in: calendar)
        let today = "01 28 29 02 03 04 30 31"
        let expected: [(FocusFilter, String)] = [
            (.today, today),
            (.inProgress, "\(today) 10 09 32 08 11 05 06 07 26 33 34 12 35"),
            (.overdue, "27 14 13"),
            (.upcoming, "19 18 15 37 16 17 20"),
            (.unscheduled, "24 25"),
            (.completed, "36 23 22 21"),
            (.all, "28 29 30 31 32 33 34 35 37 27 01 02 03 04 05 06 07 08 09 10 11 12 13 " +
                   "14 15 16 17 18 19 20 24 25 26")
        ]
        let board = FocusBoard(items: PreviewFixtures.items(chinese: false, calendar: calendar), now: now, calendar: calendar)
        for (filter, order) in expected {
            let actual = board[filter].map(\.id).joined(separator: " ")
            check(actual == order, "\(filter) expected \(order), got \(actual)")
        }
    }

    /// Reminder 18 is due at 18:00 UTC. It is due tomorrow in Shanghai but today in Los Angeles.
    private static func checkZoneShift() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = PreviewFixtures.referenceDate(in: calendar)
        let board = FocusBoard(items: PreviewFixtures.items(chinese: false, calendar: calendar), now: now, calendar: calendar)
        let active = board[.inProgress].map(\.id)
        check(active.firstIndex(of: "18").map { $0 < active.firstIndex(of: "10")! } == true &&
              !board[.upcoming].contains { $0.id == "18" }, "Reminder 18 moves into In Progress in Los Angeles")
    }

    private static func check(_ passed: Bool, _ message: String) {
        if !passed {
            print("FAIL — \(message)")
            exit(1)
        }
    }

    private static func checkReadMembership() {
        let calendar = Calendar(identifier: .gregorian)
        func day(_ day: Int) -> DateComponents { DateComponents(year: 2026, month: 12, day: day) }
        let now = calendar.date(from: day(15))!
        let items = [
            ReminderItem(id: "today", title: "", due: day(15)),
            ReminderItem(id: "active", title: "", due: day(16), creationDate: now),
            ReminderItem(id: "past", title: "", due: day(14)),
            ReminderItem(id: "later", title: "", due: day(16)),
            ReminderItem(id: "done", title: "", isCompleted: true),
            ReminderItem(id: "partial", title: "Task 10", due: DateComponents(hour: 9)),
            ReminderItem(id: "readonly", title: "Task 2", canComplete: false),
            ReminderItem(id: "editable", title: "Task 2"),
            ReminderItem(id: "older", title: "A", creationDate: now.addingTimeInterval(-120)),
            ReminderItem(id: "newer", title: "Z", due: DateComponents(year: 2026, month: 12),
                         rules: [.init(frequency: .monthly)], creationDate: now.addingTimeInterval(-60))
        ]
        let board = FocusBoard(items: items, now: now, calendar: calendar)
        let rows = Dictionary(uniqueKeysWithValues: FocusFilter.allCases.map { ($0, board[$0].map(\.id)) })
        func accepts(_ result: [FocusFilter: [String]]) -> Bool {
            FocusMembershipCheck.matches(items, now: now, calendar: calendar) { result[$0] ?? [] }
        }
        check(accepts(rows), "All reminders are accounted for, even without a usable deadline")
        for (filter, ids) in rows {
            var missing = rows
            missing[filter] = Array(ids.dropFirst())
            check(!accepts(missing), "Missing row in \(filter)")
            var duplicate = rows
            duplicate[filter] = ids + ids.prefix(1)
            check(!accepts(duplicate), "Duplicate row in \(filter)")
        }
        var unrelated = rows
        unrelated[.all]?[0] = "unexpected"
        check(!accepts(unrelated), "All must match the source IDs even when its count is correct")
        var swapped = rows
        swapped[.overdue] = rows[.upcoming]
        swapped[.upcoming] = rows[.overdue]
        check(!accepts(swapped), "Wrong groups despite identical active IDs and counts")
        check(!FocusMembershipCheck.matches(items + [items[0]], now: now, calendar: calendar) {
            rows[$0] ?? []
        }, "Duplicate source IDs")
    }

    private static func checkLists() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let now = PreviewFixtures.referenceDate(in: calendar)
        let enLists = PreviewFixtures.lists(chinese: false)
        let zhLists = PreviewFixtures.lists(chinese: true)
        check(enLists.map(\.id) == ["work", "home", "projects", "finance"], "Four ordered sample lists")
        check(zhLists.map(\.id) == enLists.map(\.id), "Chinese lists keep the same IDs")
        let board = FocusBoard(items: PreviewFixtures.items(chinese: false, calendar: calendar),
                               lists: enLists, now: now, calendar: calendar)
        for list in enLists {
            let expected = board[.all].filter { $0.item.listID == list.id }.map(\.id)
            check(board[.list(list.id)].map(\.id) == expected, "Sample list \(list.id) matches filtered All order")
        }
        check(enLists.reduce(0) { $0 + board.entries(inList: $1.id).count } == 33, "Sample list counts sum to 33 incomplete items")

        let edgeLists = PreviewFixtures.lists(chinese: false, edgeCases: true)
        let edgeBoard = FocusBoard(items: PreviewFixtures.items(chinese: false, calendar: calendar, edgeCases: true),
                                   lists: edgeLists, now: now, calendar: calendar)
        check(edgeLists.last?.id == "empty" && edgeBoard[.list("empty")].isEmpty,
              "Edge-case demo includes an empty list with count 0")
    }
}
