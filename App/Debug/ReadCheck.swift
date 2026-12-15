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
            let board = FocusBoard(items: items, now: Date(), calendar: Calendar(identifier: .gregorian))
            let active = board[.inProgress] + board[.upcoming] + board[.overdue]
            let expected = items.filter { !$0.isCompleted && $0.due != nil }
            let completed = items.filter(\.isCompleted)
            let localLists = zip(records, items).filter { $0.0.calendar?.source?.sourceType == .local }
            print("Records in local lists: \(localLists.count)")
            let passed = localLists.allSatisfy { $0.1.account.isEmpty && $0.1.list == $0.0.calendar?.title } &&
                active.count == expected.count &&
                Set(active.map(\.id)) == Set(expected.map(\.id)) &&
                Set(board[.completed].map(\.id)) == Set(completed.map(\.id)) &&
                board[.today].allSatisfy { $0.dueDay == board.today } &&
                items.filter { $0.creationDate != nil }.count == records.filter { $0.creationDate != nil }.count
            print("Records with creation time: \(items.filter { $0.creationDate != nil }.count) / \(items.count)")
            for filter in FocusFilter.allCases { print("\(filter) \(board[filter].count)") }
            print(passed ? "PASS" : "FAIL")
            exit(passed ? 0 : 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print("Fetch timed out"); exit(1) }
    }
}
#endif
