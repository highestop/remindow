#if DEBUG
import AppKit
import EventKit

/// Debug-only command-line tasks. Each one writes a JSON report and quits the app.
///
/// - `--integration-check <report>`: system read and write checks on temporary lists.
/// - `--design-fixture <manifest>`: creates two lists with sample reminders for screenshots.
/// - `--remove-design-fixture <manifest>`: removes only the lists recorded in the manifest.
/// - `--survey <report>`: read-only, aggregate counts of how existing reminders use dates and alarms.
/// - `--appearance dark|light`: forces an appearance for screenshots.
/// - `--sidebar-probe <report>`: measures the sidebar hide and show animation and width limits (`SidebarProbe`).
enum DebugTasks {
    static func runIfRequested() {
        let arguments = CommandLine.arguments
        // `--appearance dark|light` forces an appearance for screenshots without changing the system setting.
        if let index = arguments.firstIndex(of: "--appearance"), arguments.indices.contains(index + 1) {
            NSApp.appearance = NSAppearance(named: arguments[index + 1] == "dark" ? .darkAqua : .aqua)
        }
        let tasks: [(String, (URL) -> [String: Any])] = [
            ("--integration-check", { IntegrationCheck().run(report: $0) }),
            ("--design-fixture", { DesignFixture.create(manifest: $0) }),
            ("--remove-design-fixture", { DesignFixture.remove(manifest: $0) }),
            ("--survey", { _ in Survey.run() }),
        ]
        for (flag, task) in tasks {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { continue }
            let output = URL(fileURLWithPath: arguments[index + 1])
            DispatchQueue.main.async {
                var report = task(output)
                report["task"] = flag
                report["finishedAt"] = ISO8601DateFormatter().string(from: Date())
                DebugTasks.write(report, to: output)
                exit(0)
            }
            return
        }
    }

    static func write(_ report: [String: Any], to url: URL) {
        let data = (try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])) ?? Data()
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url)
    }

    /// Requests access if needed and waits for the answer.
    static func ensureAccess(_ store: EKEventStore) -> Bool {
        if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess { return true }
        let semaphore = DispatchSemaphore(value: 0)
        var granted = false
        store.requestFullAccessToReminders { result, _ in
            granted = result
            semaphore.signal()
        }
        semaphore.wait()
        return granted
    }

    static func fetch(_ store: EKEventStore, in calendars: [EKCalendar]?) -> [EKReminder] {
        let semaphore = DispatchSemaphore(value: 0)
        var result: [EKReminder] = []
        store.fetchReminders(matching: store.predicateForReminders(in: calendars)) { reminders in
            result = reminders ?? []
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }

    static func day(_ offset: Int, hour: Int? = nil, minute: Int = 0, calendar: Calendar = .current) -> DateComponents {
        let today = calendar.startOfDay(for: Date())
        let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        if let hour {
            let timed = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
            return ReminderRules.components(for: timed, includesTime: true, timeZone: calendar.timeZone, calendar: calendar)
        }
        return calendar.dateComponents([.year, .month, .day], from: date)
    }
}

// MARK: - Integration check

private final class IntegrationCheck {
    private var checks: [[String: Any]] = []
    private var lists: [String] = []
    /// EventKit loads fields lazily. Keep the reader alive until the next check.
    private let reader = EKEventStore()
    private let calendar = Calendar.current

    func run(report: URL) -> [String: Any] {
        let store = ReminderStore()
        guard DebugTasks.ensureAccess(store.eventStore) else {
            return ["passed": false, "failures": ["Reminders access was not granted"]]
        }
        store.refreshAccess()
        let suffix = String(UUID().uuidString.prefix(8))
        let undo = UndoManager()
        undo.groupsByEvent = false

        // 1. Lists
        let listA = store.createList(title: "AER Check \(suffix) A", color: ListPalette.cgColor(.systemPurple))
        let listB = store.createList(title: "AER Check \(suffix) B", color: ListPalette.cgColor(.systemOrange))
        lists = [listA, listB].compactMap { $0 }
        record("lists.create", listA != nil && listB != nil, "created \(lists.count) temporary lists")
        guard let listA, let listB else { return finish(store) }

        // Read a timed range through an independent EventKit client.
        var morning = DebugTasks.day(1, hour: 9)
        var evening = DebugTasks.day(1, hour: 17)
        morning.timeZone = nil
        evening.timeZone = nil
        let rangeID = store.createReminder(title: "Timed", listID: listA,
            schedule: ReminderSchedule(start: morning, due: evening), undoManager: nil)
        let range = fresh(rangeID)
        record("reminder.zonedTimes",
               range?.startDateComponents?.timeZone != nil && range?.dueDateComponents?.timeZone != nil
               && sameMoment(range?.startDateComponents, morning) && sameMoment(range?.dueDateComponents, evening),
               "start \(describe(range?.startDateComponents)), due \(describe(range?.dueDateComponents))")
        if let range, let rangeID {
            let original = ReminderDraft(item: ReminderStore.makeItem(range), now: Date(), calendar: calendar)
            var draft = original
            draft.notes = "Edited locally"
            let moved = DebugTasks.day(2, hour: 18)
            range.dueDateComponents = moved
            try? reader.save(range, commit: true)
            store.apply(draft.changes(from: original, calendar: calendar), to: rangeID, undoManager: nil)
            let result = fresh(rangeID)
            record("reminder.concurrentEdit", result?.notes == draft.notes && sameMoment(result?.dueDateComponents, moved),
                   "due after note edit \(describe(result?.dueDateComponents))")
        }

        // 2. Create with an all-day start and a timed due date.
        let start = DebugTasks.day(1)
        let due = DebugTasks.day(2, hour: 10, minute: 30)
        let id = store.createReminder(title: "Check", listID: listA, schedule: ReminderSchedule(start: start, due: due), undoManager: nil)
        var readback = fresh(id)
        record(
            "reminder.create",
            readback != nil
                && sameMoment(readback?.startDateComponents, start)
                && readback?.dueDateComponents?.timeZone != nil
                && ReminderRules.sameValue(readback?.dueDateComponents, due),
            "start \(describe(readback?.startDateComponents)), due \(describe(readback?.dueDateComponents))"
        )
        let dueDate = ReminderRules.date(from: due, calendar: calendar)
        record(
            "reminder.create.alarm",
            readback?.alarms?.contains { $0.absoluteDate == dueDate } ?? false,
            "alarms \(alarmSummary(readback))"
        )
        guard let id else { return finish(store) }

        // 3. Fields written by other clients survive an edit made here.
        if let raw = store.eventStore.calendarItem(withIdentifier: id) as? EKReminder {
            raw.notes = "Written elsewhere"
            raw.url = URL(string: "https://example.com/elsewhere")
            raw.priority = 1
            raw.addAlarm(EKAlarm(relativeOffset: -3600))
            try? store.eventStore.save(raw, commit: true)
        }
        store.apply(ReminderChanges(title: "Check renamed"), to: id, undoManager: nil)
        readback = fresh(id)
        record(
            "reminder.edit.preservesFields",
            readback?.title == "Check renamed"
                && readback?.notes == "Written elsewhere"
                && readback?.url?.absoluteString == "https://example.com/elsewhere"
                && readback?.priority == 1
                && sameMoment(readback?.startDateComponents, start)
                && ReminderRules.sameValue(readback?.dueDateComponents, due)
                && (readback?.alarms?.count ?? 0) == 2,
            "title \(readback?.title ?? "nil"), priority \(readback?.priority ?? -1), alarms \(alarmSummary(readback))"
        )

        // 4. Moving the due time moves its alarm and keeps the start and the other alarm.
        let newDue = DebugTasks.day(3, hour: 11)
        store.apply(ReminderChanges(due: .some(newDue)), to: id, undoManager: nil)
        readback = fresh(id)
        let newDueDate = ReminderRules.date(from: newDue, calendar: calendar)
        let absolute = readback?.alarms?.compactMap(\.absoluteDate) ?? []
        record(
            "reminder.due.movesAlarm",
            sameMoment(readback?.startDateComponents, start)
                && ReminderRules.sameValue(readback?.dueDateComponents, newDue)
                && absolute == [newDueDate].compactMap { $0 }
                && (readback?.alarms?.contains { $0.absoluteDate == nil && $0.relativeOffset == -3600 } ?? false),
            "due \(describe(readback?.dueDateComponents)), alarms \(alarmSummary(readback))"
        )

        // 5. An all-day due date drops the due-time alarm.
        let allDayDue = DebugTasks.day(3)
        store.apply(ReminderChanges(due: .some(allDayDue)), to: id, undoManager: nil)
        readback = fresh(id)
        record(
            "reminder.due.allDayDropsAlarm",
            ReminderRules.sameValue(readback?.dueDateComponents, allDayDue)
                && (readback?.alarms?.allSatisfy { $0.absoluteDate == nil } ?? false),
            "due \(describe(readback?.dueDateComponents)), alarms \(alarmSummary(readback))"
        )

        // 6. Completion and undo.
        store.setCompleted(true, ids: [id], undoManager: undo)
        readback = fresh(id)
        let completed = readback?.isCompleted == true && readback?.completionDate != nil
        undo.undo()
        readback = fresh(id)
        record("reminder.complete.undo", completed && readback?.isCompleted == false, "completed \(completed), after undo \(readback?.isCompleted ?? true)")

        // 7. Moving keeps the record and its fields.
        store.apply(ReminderChanges(listID: listB), to: id, undoManager: nil)
        readback = fresh(id)
        record(
            "reminder.move.keepsRecord",
            readback?.calendar?.calendarIdentifier == listB
                && readback?.title == "Check renamed"
                && readback?.notes == "Written elsewhere"
                && sameMoment(readback?.startDateComponents, start),
            "list \(readback?.calendar?.title ?? "nil")"
        )

        // 8. Deleting and undoing restores the fields.
        undo.beginUndoGrouping()
        store.deleteReminders([id], undoManager: undo)
        undo.endUndoGrouping()
        let deleted = fresh(id) == nil
        undo.undo()
        let restored = DebugTasks.fetch(store.eventStore, in: nil).first {
            $0.calendar?.calendarIdentifier == listB && $0.title == "Check renamed"
        }
        record(
            "reminder.delete.undo",
            deleted && restored?.notes == "Written elsewhere"
                && restored?.priority == 1
                && sameMoment(restored?.startDateComponents, start)
                && ReminderRules.sameValue(restored?.dueDateComponents, allDayDue),
            "deleted \(deleted), restored \(restored != nil)"
        )

        // 9. Smart-list membership of records read back from the system.
        let cases: [(String, ReminderSchedule, Set<SmartList>)] = [
            ("overdue", ReminderSchedule(due: DebugTasks.day(-1)), [.overdue, .all]),
            ("inProgress", ReminderSchedule(start: DebugTasks.day(-1), due: DebugTasks.day(1)), [.inProgress, .all]),
            ("upcoming", ReminderSchedule(due: DebugTasks.day(2)), [.upcoming, .all]),
            ("today", ReminderSchedule(due: DebugTasks.day(0)), [.today, .inProgress, .all]),
            ("undated", ReminderSchedule(), [.all]),
        ]
        var ids: [String: String] = [:]
        for (name, schedule, _) in cases {
            ids[name] = store.createReminder(title: "Status \(name)", listID: listA, schedule: schedule, undoManager: nil)
        }
        let items = DebugTasks.fetch(store.eventStore, in: nil).map(ReminderStore.makeItem)
        let now = Date()
        for (name, _, expected) in cases {
            guard let item = items.first(where: { $0.id == ids[name] }) else {
                record("rules.\(name)", false, "not read back")
                continue
            }
            let actual = Set(SmartList.allCases.filter { ReminderRules.matches(item, smartList: $0, now: now, calendar: calendar) })
            record("rules.\(name)", actual == expected, "lists \(actual.map(\.rawValue).sorted()), start \(describe(item.schedule.start)), due \(describe(item.schedule.due))")
        }

        // 10. A rename must preserve the raw color even when the UI adapts it.
        reader.reset()
        let originalColor = reader.calendar(withIdentifier: listA)?.cgColor
        let renamedTitle = "AER Check \(suffix) renamed"
        store.updateList(listA, title: renamedTitle, color: nil)
        reader.reset()
        let renamed = reader.calendar(withIdentifier: listA)
        record(
            "lists.rename.preservesColor",
            renamed?.title == renamedTitle && originalColor != nil && renamed?.cgColor == originalColor
                && store.list(listA)?.color == RemindersPalette.purple,
            "renamed \(renamed?.title == renamedTitle), color preserved \(renamed?.cgColor == originalColor), purple \(store.list(listA)?.color == RemindersPalette.purple)"
        )

        return finish(store)
    }

    private func finish(_ store: ReminderStore) -> [String: Any] {
        for id in lists { store.deleteList(id) }
        let remaining = lists.filter { EKEventStore().calendar(withIdentifier: $0) != nil }
        let failures = checks.filter { ($0["passed"] as? Bool) != true }.compactMap { $0["id"] as? String }
        return [
            "passed": failures.isEmpty && remaining.isEmpty,
            "failures": failures,
            "checks": checks,
            "cleanup": remaining.isEmpty ? "cleaned" : "remaining \(remaining.count) lists",
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
            "timeZone": TimeZone.current.identifier,
        ]
    }

    /// EventKit stores a date-only start next to a timed due date as midnight, so compare resolved moments.
    private func sameMoment(_ lhs: DateComponents?, _ rhs: DateComponents?) -> Bool {
        lhs.flatMap { ReminderRules.date(from: $0, calendar: calendar) } == rhs.flatMap { ReminderRules.date(from: $0, calendar: calendar) }
    }

    /// Clear the independent reader's cache before checking the last committed change.
    private func fresh(_ id: String?) -> EKReminder? {
        guard let id else { return nil }
        reader.reset()
        return reader.calendarItem(withIdentifier: id) as? EKReminder
    }

    private func record(_ id: String, _ passed: Bool, _ detail: String) {
        checks.append(["id": id, "passed": passed, "detail": detail])
    }

    private func describe(_ components: DateComponents?) -> String {
        guard let components else { return "nil" }
        var text = String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        if let hour = components.hour { text += String(format: " %02d:%02d", hour, components.minute ?? 0) }
        if let zone = components.timeZone { text += " \(zone.identifier)" }
        return text
    }

    private func alarmSummary(_ reminder: EKReminder?) -> String {
        let alarms = reminder?.alarms ?? []
        return alarms.map { $0.absoluteDate.map { "at \($0)" } ?? "offset \(Int($0.relativeOffset))" }.joined(separator: ", ")
    }
}

// MARK: - Design fixture

private enum DesignFixture {
    static func create(manifest: URL) -> [String: Any] {
        let store = EKEventStore()
        guard DebugTasks.ensureAccess(store), let source = store.defaultCalendarForNewReminders()?.source else {
            return ["status": "failed", "reason": "no access or default account"]
        }
        let plan: [(String, NSColor, [(String, ReminderSchedule, Int, Bool, String?, Bool)])] = [
            ("Work", .systemBlue, [
                ("Prepare quarterly review deck", ReminderSchedule(start: DebugTasks.day(-2), due: DebugTasks.day(0, hour: 17)), 0, false, "Slides for Friday’s review", false),
                ("Team standup", ReminderSchedule(start: DebugTasks.day(0, hour: 10), due: DebugTasks.day(0, hour: 10, minute: 30)), 0, false, nil, true),
                ("Send contract to legal", ReminderSchedule(due: DebugTasks.day(-1, hour: 18)), 1, false, nil, false),
                ("Design review", ReminderSchedule(start: DebugTasks.day(1, hour: 14), due: DebugTasks.day(1, hour: 15)), 0, false, nil, false),
                ("Ship release notes", ReminderSchedule(start: DebugTasks.day(-1), due: DebugTasks.day(3)), 5, false, nil, false),
                ("Book flights for offsite", ReminderSchedule(due: DebugTasks.day(-2)), 0, true, nil, false),
            ]),
            ("Personal", .systemOrange, [
                ("Pick up dry cleaning", ReminderSchedule(due: DebugTasks.day(0)), 0, false, nil, false),
                ("Pay electricity bill", ReminderSchedule(due: DebugTasks.day(-3)), 0, false, "Online banking", false),
                ("Dentist appointment", ReminderSchedule(start: DebugTasks.day(2, hour: 9, minute: 30), due: DebugTasks.day(2, hour: 10, minute: 30)), 0, false, nil, false),
                ("Read a book on design", ReminderSchedule(start: DebugTasks.day(-5), due: DebugTasks.day(10)), 9, false, nil, false),
                ("Weekly groceries", ReminderSchedule(due: DebugTasks.day(0, hour: 19)), 0, false, nil, true),
                ("Renew passport", ReminderSchedule(due: DebugTasks.day(-6)), 0, true, nil, false),
                ("Plan weekend trip", ReminderSchedule(), 0, false, nil, false),
            ]),
        ]
        var recorded: [[String: String]] = []
        do {
            for (name, color, reminders) in plan {
                let list = EKCalendar(for: .reminder, eventStore: store)
                list.source = source
                list.title = name
                list.cgColor = ListPalette.cgColor(color)
                try store.saveCalendar(list, commit: true)
                recorded.append(["id": list.calendarIdentifier, "name": name])
                for (title, schedule, priority, completed, notes, repeats) in reminders {
                    let reminder = EKReminder(eventStore: store)
                    reminder.calendar = list
                    reminder.title = title
                    reminder.notes = notes
                    reminder.priority = priority
                    reminder.startDateComponents = schedule.start
                    reminder.dueDateComponents = schedule.due
                    ReminderStore.syncDueAlarm(of: reminder, previousDue: nil, calendar: .current)
                    if repeats {
                        reminder.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
                    }
                    reminder.isCompleted = completed
                    try store.save(reminder, commit: false)
                }
                try store.commit()
            }
        } catch {
            DebugTasks.write(["status": "partial", "lists": recorded], to: manifest)
            return ["status": "failed", "reason": error.localizedDescription, "lists": recorded]
        }
        let report: [String: Any] = ["status": "created", "lists": recorded]
        return report
    }

    static func remove(manifest: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: manifest),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lists = json["lists"] as? [[String: String]]
        else {
            return ["status": "failed", "reason": "manifest not readable"]
        }
        let store = EKEventStore()
        guard DebugTasks.ensureAccess(store) else { return ["status": "failed", "reason": "no access"] }
        var skipped: [String] = []
        for entry in lists {
            guard let id = entry["id"], let name = entry["name"], let list = store.calendar(withIdentifier: id) else { continue }
            guard list.title == name else {
                skipped.append(name)
                continue
            }
            try? store.removeCalendar(list, commit: true)
        }
        let remaining = lists.compactMap { $0["id"] }.filter { EKEventStore().calendar(withIdentifier: $0) != nil }
        return [
            "status": remaining.isEmpty ? "cleaned" : "remaining",
            "skippedRenamed": skipped,
            "lists": lists,
        ]
    }
}

// MARK: - Survey

/// Aggregate counts only. No titles, notes, or list names leave the system.
private enum Survey {
    static func run() -> [String: Any] {
        let store = EKEventStore()
        guard DebugTasks.ensureAccess(store) else { return ["status": "failed", "reason": "no access"] }
        let calendar = Calendar.current
        let reminders = DebugTasks.fetch(store, in: nil)
        var counts: [String: Int] = [:]
        func bump(_ key: String) { counts[key, default: 0] += 1 }
        for reminder in reminders {
            bump("total")
            if reminder.isCompleted { bump("completed") }
            let start = reminder.startDateComponents
            let due = reminder.dueDateComponents
            if let due {
                bump("due")
                if ReminderRules.hasTime(due) {
                    bump("due.timed")
                    if due.timeZone != nil { bump("due.timed.withTimeZone") }
                    let dueDate = ReminderRules.date(from: due, calendar: calendar)
                    if reminder.alarms?.contains(where: { $0.absoluteDate == dueDate }) == true {
                        bump("due.timed.alarmAtDue")
                    }
                    if (reminder.alarms ?? []).isEmpty { bump("due.timed.noAlarms") }
                } else if !(reminder.alarms ?? []).isEmpty {
                    bump("due.allDay.withAlarms")
                }
            }
            if let start {
                bump("start")
                if ReminderRules.hasTime(start) { bump("start.timed") }
                if due == nil { bump("start.withoutDue") }
                if ReminderRules.sameValue(start, due) { bump("start.equalsDue") }
                if let due,
                   let startDate = ReminderRules.date(from: start, calendar: calendar),
                   let dueDate = ReminderRules.date(from: due, calendar: calendar) {
                    if calendar.isDate(startDate, inSameDayAs: dueDate) { bump("start.sameDayAsDue") }
                    if startDate > dueDate { bump("start.afterDue") }
                }
            } else if due != nil {
                bump("dueWithoutStart")
            }
            if reminder.hasRecurrenceRules { bump("recurring") }
        }
        let sources = Set(store.calendars(for: .reminder).compactMap { $0.source }).map { source -> String in
            switch source.sourceType {
            case .local: return "local"
            case .calDAV: return "calDAV"
            case .exchange: return "exchange"
            default: return "other(\(source.sourceType.rawValue))"
            }
        }
        return ["status": "ok", "counts": counts, "sourceTypes": sources.sorted(), "lists": store.calendars(for: .reminder).count]
    }
}
#endif
