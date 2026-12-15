import Foundation

@main
struct PreviewFixturesTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        let ids = (1...37).map { String(format: "%02d", $0) }
        let today = "01 28 29 02 03 04 30 31"
        let expected: [(FocusFilter, String)] = [
            (.today, today),
            (.inProgress, today + " 10 09 32 08 11 05 06 07 26 33 34 12 35"),
            (.overdue, "27 14 13"),
            (.upcoming, "19 18 15 37 16 17 20"),
            (.completed, "36 23 22 21")
        ]

        for chinese in [false, true] {
            let language = chinese ? "zh-Hans" : "en"
            let items = PreviewFixtures.items(chinese: chinese, calendar: calendar)
            let actualIDs = items.map(\.id).sorted()
            check(actualIDs == ids, "\(language) expected 01–37 once each, got \(actualIDs)")
            check(Set(items.map(\.list)).count == 4, "Four sample lists")
            check(items.allSatisfy { $0.creationDate != nil && $0.account.isEmpty }, "Local creation dates and list names")
            check(items.filter { !$0.isCompleted }.allSatisfy { $0.alarms.isEmpty }, "No active example alarms")
            let variants = PreviewFixtures.items(chinese: chinese, calendar: calendar, edgeCases: true)
            check(variants.map(\.id) == items.map(\.id), "Metadata variants keep the same sample IDs")
            check(variants.contains { $0.creationDate == nil } && variants.contains { !$0.account.isEmpty } &&
                  variants.contains { $0.location != nil }, "Missing dates, account labels and locations")
            for item in items {
                let prefix = item.title.prefix(while: { $0.isNumber })
                check(String(prefix) == item.id, "\(language) title number for \(item.id)")
            }

            let board = FocusBoard(items: items, now: now, calendar: calendar)
            for (filter, order) in expected {
                let actual = board[filter].map(\.id).joined(separator: " ")
                check(actual == order, "\(language) \(filter) expected \(order), got \(actual)")
            }
            let visible = Set(FocusFilter.allCases.flatMap { board[$0].map(\.id) })
            let hidden = items.filter { !visible.contains($0.id) }
            check(hidden.map(\.id).sorted() == ["24", "25"] && hidden.allSatisfy { !$0.isCompleted && $0.due == nil },
                  "\(language) only unfinished, undated items 24 and 25 should be hidden")
        }
        print("PASS — 37 fixtures, 2 languages, 5 ordered filters and 2 hidden reminders")
    }

    private static func check(_ passed: Bool, _ message: String) {
        if !passed {
            print("FAIL — \(message)")
            exit(1)
        }
    }
}
