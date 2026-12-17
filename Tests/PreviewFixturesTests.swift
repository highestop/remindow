import Foundation

@main
struct PreviewFixturesTests {
    static func main() {
        // Reminder 18 is due at 18:00 UTC. Its local date and order relative to 10 vary by zone.
        verify(zone: "Asia/Shanghai", next: "10", upcoming: "19 18 15 37 16 17 20")
        verify(zone: "America/Los_Angeles", next: "18 10", upcoming: "19 15 37 16 17 20")
        verify(zone: "UTC", next: "10 18", upcoming: "19 15 37 16 17 20")
        print("PASS — 37 fixtures, 2 languages, 3 time zones, 7 ordered filters and full coverage")
    }

    private static func verify(zone: String, next: String, upcoming: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        let now = PreviewFixtures.referenceDate(in: calendar)
        let ids = (1...37).map { String(format: "%02d", $0) }
        let today = "01 28 29 02 03 04 30 31"
        let expected: [(FocusFilter, String)] = [
            (.today, today),
            (.inProgress, "\(today) \(next) 09 32 08 11 05 06 07 26 33 34 12 35"),
            (.overdue, "27 14 13"),
            (.upcoming, upcoming),
            (.unscheduled, "24 25"),
            (.completed, "36 23 22 21"),
            (.all, "28 29 30 31 32 33 34 35 36 37 27 01 02 03 04 05 06 07 08 09 10 11 12 13 " +
                   "14 15 16 17 18 19 20 21 22 23 24 25 26")
        ]

        checkReadMembership(in: calendar)
        for chinese in [false, true] {
            let language = chinese ? "zh-Hans" : "en"
            let items = PreviewFixtures.items(chinese: chinese, calendar: calendar)
            let actualIDs = items.map(\.id).sorted()
            check(actualIDs == ids, "\(language) expected 01–37 once each, got \(actualIDs)")
            check(Set(items.map(\.list)).count == 4, "Four sample lists")
            check(items.allSatisfy { ($0.creationDate ?? .distantFuture) < now && $0.account.isEmpty },
                  "\(language) \(zone) local samples must exist before the demo starts")
            check(items.filter { !$0.isCompleted }.allSatisfy { $0.alarms.isEmpty }, "No active example alarms")
            let variants = PreviewFixtures.items(chinese: chinese, calendar: calendar, edgeCases: true)
            check(variants.map(\.id) == items.map(\.id), "Metadata variants keep the same sample IDs")
            check(variants.contains { $0.creationDate == nil } && variants.contains { !$0.account.isEmpty } &&
                  variants.contains { $0.location != nil }, "Missing dates, account labels and locations")
            let multiple = variants.first { $0.id == "01" }
            check(multiple?.rules.count == 2 && items.first { $0.id == "01" }?.rules.isEmpty == true,
                  "Multiple rules appear only in the edge-case demo")
            for item in items {
                let prefix = item.title.prefix(while: { $0.isNumber })
                check(String(prefix) == item.id, "\(language) title number for \(item.id)")
            }

            let board = FocusBoard(items: items, now: now, calendar: calendar)
            for (filter, order) in expected {
                let actual = board[filter].map(\.id).joined(separator: " ")
                check(actual == order, "\(language) \(zone) \(filter) expected \(order), got \(actual)")
            }
            let primary = FocusFilter.allCases.filter { $0 != .today && $0 != .all }
            check(primary.flatMap { board[$0].map(\.id) }.sorted() == ids,
                  "\(language) \(zone) the five primary filters cover every reminder exactly once")
        }
    }

    private static func check(_ passed: Bool, _ message: String) {
        if !passed {
            print("FAIL — \(message)")
            exit(1)
        }
    }

    private static func checkReadMembership(in calendar: Calendar) {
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
        check(rows[.unscheduled] == ["newer", "older", "editable", "readonly", "partial"],
              "Newest creation time first, missing times last, then natural title and ID")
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
}
