import AppKit
import EventKit

private func recurrence(_ rule: RepeatRule) throws -> EKRecurrenceRule {
    let frequency: EKRecurrenceFrequency
    switch rule.frequency {
    case .daily: frequency = .daily
    case .weekly: frequency = .weekly
    case .monthly: frequency = .monthly
    case .yearly: frequency = .yearly
    }
    let end = rule.end.map { EKRecurrenceEnd(end: $0) } ??
        (rule.count > 0 ? EKRecurrenceEnd(occurrenceCount: rule.count) : nil)
    let days = try rule.weekdays.map { weekday in
        guard let day = EKWeekday(rawValue: weekday.day) else { throw Stop.invalidFixtures }
        return EKRecurrenceDayOfWeek(day, weekNumber: weekday.ordinal)
    }
    func numbers(_ values: [Int]) -> [NSNumber]? { values.isEmpty ? nil : values.map { NSNumber(value: $0) } }
    return EKRecurrenceRule(recurrenceWith: frequency, interval: rule.interval,
        daysOfTheWeek: days.isEmpty ? nil : days, daysOfTheMonth: numbers(rule.monthDays),
        monthsOfTheYear: numbers(rule.months), weeksOfTheYear: numbers(rule.weeks),
        daysOfTheYear: numbers(rule.yearDays), setPositions: numbers(rule.positions), end: end)
}

@main
enum LocalExamples {
    static let fixtures = PreviewFixtures.items(chinese: true)
    static let directory = URL.applicationSupportDirectory.appending(path: "AER Local Examples")
    static let file = directory.appending(path: "local-examples.json")

    static func main() async {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            if args.isEmpty {
                let plan = try Plan(fixtures, saved: Manifest(), catalog: [], now: .distantFuture)
                print("Offline: \(plan.names.count) local lists, \(plan.samples.count) examples. No Reminders access.")
                for name in plan.newLists { print(name, plan.samples.filter { $0.list == name }.map(\.id).joined(separator: ", ")) }
                return
            }
            guard args == ["--check"] || args == ["--add-missing"] else {
                print("Usage: run.sh [--test | --check | --add-missing]")
                exit(2)
            }
            let write = args == ["--add-missing"]
            let store = EKEventStore()
            if EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
                _ = try await store.requestFullAccessToReminders()
            }
            guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { throw Stop.permission }
            // Serialize writers across the read, append and verification steps.
            var lock: Int32 = -1
            if write {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                lock = open(directory.appending(path: "writer.lock").path, O_CREAT | O_RDWR, 0o600)
                guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw Stop.busy }
            }
            defer { if lock >= 0 { close(lock) } }
            let added = try await compare(store, write: write)
            if added { _ = try await compare(EKEventStore(), write: false) }
            print("PASS")
        } catch let stop as Stop {
            print("STOP", stop)
            exit(1)
        } catch {
            // Framework errors can contain private values. Do not print them.
            print("STOP: check permission, the manifest and local list availability.")
            exit(1)
        }
    }

    static func compare(_ store: EKEventStore, write: Bool) async throws -> Bool {
        var saved = FileManager.default.fileExists(atPath: file.path)
            ? try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: file)) : Manifest()
        func persist() throws { try JSONEncoder().encode(saved).write(to: file, options: .atomic) }
        let calendars = store.calendars(for: .reminder)
        let catalog = calendars.map { list in
            let local = list.source?.sourceType == .local && list.allowsContentModifications
            return ListInfo(name: list.title, id: list.calendarIdentifier,
                            writableLocalSource: local ? list.source.sourceIdentifier : nil)
        }
        let plan = try Plan(fixtures, saved: saved, catalog: catalog, now: Date())
        var lists = calendars.filter { saved.lists[$0.title] == $0.calendarIdentifier }
        var records: [EKReminder] = []
        if !lists.isEmpty {
            let predicate = store.predicateForReminders(in: lists)
            let fetched: [EKReminder]? = await withCheckedContinuation { result in
                store.fetchReminders(matching: predicate) { result.resume(returning: $0) }
            }
            guard let fetched else { throw Stop.fetchFailed }
            records = fetched
        }
        let missing = try plan.missing(from: records.map { ($0.calendar?.calendarIdentifier ?? "", ReminderItem($0)) })
        let differentDates = fixtures.filter { sample in
            guard let row = records.first(where: { $0.calendarItemIdentifier == saved.records[sample.id] }) else { return false }
            guard let actual = row.creationDate, let expected = sample.creationDate else { return true }
            return !Calendar.current.isDate(actual, equalTo: expected, toGranularity: .minute)
        }
        print("Matched \(records.count) of \(fixtures.count). System creation times differing: \(differentDates.count).")
        guard !missing.isEmpty else { return false }
        print("Missing:", missing.map(\.id).joined(separator: ", "))
        guard write else { throw Stop.incomplete }

        let local = calendars.filter { $0.source?.sourceType == .local && $0.allowsContentModifications }
        let candidates = lists.isEmpty ? local : lists
        guard let source = candidates.first?.source, source.sourceType == .local,
              Set(candidates.map { $0.source.sourceIdentifier }).count == 1 else { throw Stop.listConflict }
        try persist()
        for name in plan.newLists {
            let list = EKCalendar(for: .reminder, eventStore: store)
            list.source = source
            list.title = name
            if let color = fixtures.first(where: { $0.list == name })?.color {
                list.cgColor = NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1).cgColor
            }
            try store.saveCalendar(list, commit: true)
            guard list.source?.sourceType == .local else { throw Stop.listConflict }
            saved.lists[name] = list.calendarIdentifier
            try persist()
            lists.append(list)
        }
        var additions = [String: EKReminder]()
        for sample in missing {
            guard let list = lists.first(where: { $0.calendarIdentifier == saved.lists[sample.list] }),
                  list.source?.sourceType == .local, list.title == sample.list, list.allowsContentModifications
            else { throw Stop.listConflict }
            let row = EKReminder(eventStore: store)
            row.calendar = list
            row.title = sample.title
            row.notes = sample.notes
            row.location = sample.location
            row.url = sample.url
            row.priority = sample.priority
            var due = sample.due
            due?.calendar = Calendar(identifier: .gregorian)
            row.dueDateComponents = due
            for rule in sample.rules { row.addRecurrenceRule(try recurrence(rule)) }
            if let done = sample.completionDate { row.completionDate = done }
            if let date = plan.alerts[sample.id] { row.addAlarm(EKAlarm(absoluteDate: date)) }
            try store.save(row, commit: false)
            additions[sample.id] = row
        }
        try store.commit()
        for (id, row) in additions { saved.records[id] = row.calendarItemIdentifier }
        try persist()
        print("Added \(additions.count) examples. Verifying.")
        return true
    }
}
