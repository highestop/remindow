#if DEBUG
import EventKit
import Foundation

/// Reports aggregate results only. Never prompt, log titles or change system data.
enum ReadCheck {
    static func run() {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            print("Read check requires an existing Reminders grant.")
            exit(2)
        }
        let events = EKEventStore()
        events.fetchReminders(matching: events.predicateForReminders(in: nil)) { records in
            defer { withExtendedLifetime(events) {} }
            guard let records else { print("Fetch failed"); exit(1) }
            let items = records.map(ReminderItem.init)
            let now = Date()
            let calendar = Calendar(identifier: .gregorian)
            let board = FocusBoard(items: items, now: now, calendar: calendar)
            let projected = zip(records, items).allSatisfy { record, item in
                let source = record.calendar?.source
                return item.id == record.calendarItemIdentifier && item.isCompleted == record.isCompleted &&
                    item.due == record.dueDateComponents && item.creationDate == record.creationDate &&
                    item.list == (record.calendar?.title ?? "") &&
                    item.account == (source?.sourceType == .local ? "" : (source?.title ?? "")) &&
                    item.canComplete == (record.calendar?.allowsContentModifications ?? false)
            }
            let visible = Set(FocusFilter.primary.flatMap { board[$0].map(\.id) })
            let missing = items.filter { !visible.contains($0.id) }.count
            let passed = projected && missing == 0 && FocusMembershipCheck.matches(items, now: now, calendar: calendar) {
                board[$0].map(\.id)
            }
            print("Records in local lists: \(records.filter { $0.calendar?.source?.sourceType == .local }.count)")
            print("Records with creation time: \(items.filter { $0.creationDate != nil }.count) / \(items.count)")
            for filter in FocusFilter.allCases { print("\(filter) \(board[filter].count)") }
            print("Records missing from primary filters: \(missing) / \(items.count)")
            print(passed ? "PASS" : "FAIL")
            exit(passed ? 0 : 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print("Fetch timed out"); exit(1) }
    }
}
#endif
