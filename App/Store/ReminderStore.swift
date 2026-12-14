import AppKit
import EventKit
import SwiftUI

/// A value snapshot of a system reminder list.
struct ReminderList: Identifiable, Equatable {
    let id: String
    var title: String
    var color: NSColor
    var sourceID: String
    var sourceTitle: String
    var isWritable: Bool

    var swiftUIColor: Color { Color(nsColor: color) }
}

/// Field changes for one reminder. `nil` leaves a field untouched.
struct ReminderChanges {
    var title: String?
    var notes: String??
    var url: URL??
    var start: DateComponents??
    var due: DateComponents??
    var priority: Int?
    var listID: String?
    var isCompleted: Bool?

    var isEmpty: Bool {
        title == nil && notes == nil && url == nil && start == nil && due == nil
            && priority == nil && listID == nil && isCompleted == nil
    }
}

enum ReminderStoreError: LocalizedError {
    case reminderNotFound
    case listNotFound
    case listNotWritable
    case differentAccount
    case noDefaultAccount

    var errorDescription: String? {
        switch self {
        case .reminderNotFound: return String(localized: "The reminder no longer exists.")
        case .listNotFound: return String(localized: "The list no longer exists.")
        case .listNotWritable: return String(localized: "This list can’t be changed.")
        case .differentAccount: return String(localized: "Reminders can only move between lists in the same account.")
        case .noDefaultAccount: return String(localized: "No account is available for new lists.")
        }
    }
}

/// Reads and writes system Reminders through EventKit. System Reminders is the only source of task data.
final class ReminderStore: ObservableObject {
    enum Access: Equatable {
        case notDetermined
        case granted
        case denied
    }

    @Published private(set) var access: Access
    @Published private(set) var lists: [ReminderList] = []
    @Published private(set) var items: [ReminderItem] = [] {
        didSet { rebuildSpans() }
    }
    @Published private(set) var hasLoaded = false
    @Published private(set) var now = Date()
    /// Reminders that were just completed stay visible briefly, as in the system app.
    @Published private(set) var lingeringIDs: Set<String> = []
    @Published var errorMessage: String?

    let eventStore = EKEventStore()
    private(set) var spans: [String: ReminderSpan] = [:]
    private var observers: [NSObjectProtocol] = []
    private var clock: Timer?
    private var pendingReload: DispatchWorkItem?
    private var fetchGeneration = 0

    var calendar: Calendar { Calendar.autoupdatingCurrent }

    init() {
        access = Self.currentAccess()
        observeSystem()
        startClock()
        if access == .granted {
            reload()
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        clock?.invalidate()
    }

    // MARK: Access

    static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func requestAccess() {
        eventStore.requestFullAccessToReminders { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.access = Self.currentAccess()
                if self.access == .granted {
                    self.reload()
                }
            }
        }
    }

    func refreshAccess() {
        let current = Self.currentAccess()
        if current != access {
            access = current
            if current == .granted { reload() }
        }
    }

    // MARK: Reading

    func reload() {
        guard access == .granted else { return }
        lists = makeLists()
        fetchGeneration += 1
        let generation = fetchGeneration
        let predicate = eventStore.predicateForReminders(in: nil)
        eventStore.fetchReminders(matching: predicate) { [weak self] reminders in
            let snapshot = (reminders ?? []).map(Self.makeItem)
            DispatchQueue.main.async {
                guard let self, generation == self.fetchGeneration else { return }
                self.items = snapshot
                self.hasLoaded = true
            }
        }
    }

    private func scheduleReload() {
        pendingReload?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reload() }
        pendingReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func makeLists() -> [ReminderList] {
        let defaultSourceID = eventStore.defaultCalendarForNewReminders()?.source?.sourceIdentifier
        // `sorted` is stable, so lists keep the order EventKit returns within each account.
        return eventStore.calendars(for: .reminder)
            .map { calendar in
                ReminderList(
                    id: calendar.calendarIdentifier,
                    title: calendar.title,
                    color: ListPalette.displayColor(for: calendar.cgColor ?? NSColor.systemBlue.cgColor),
                    sourceID: calendar.source?.sourceIdentifier ?? "",
                    sourceTitle: calendar.source?.title ?? "",
                    isWritable: calendar.allowsContentModifications
                )
            }
            .sorted { lhs, rhs in
                let leftDefault = lhs.sourceID == defaultSourceID
                let rightDefault = rhs.sourceID == defaultSourceID
                if leftDefault != rightDefault { return leftDefault }
                return lhs.sourceTitle.localizedStandardCompare(rhs.sourceTitle) == .orderedAscending
            }
    }

    static func makeItem(_ reminder: EKReminder) -> ReminderItem {
        ReminderItem(
            id: reminder.calendarItemIdentifier,
            listID: reminder.calendar?.calendarIdentifier ?? "",
            title: reminder.title ?? "",
            notes: reminder.notes,
            url: reminder.url,
            schedule: ReminderRules.systemSchedule(start: reminder.startDateComponents,
                                                   due: reminder.dueDateComponents, calendar: .current),
            priority: reminder.priority,
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            creationDate: reminder.creationDate,
            isRecurring: reminder.hasRecurrenceRules,
            repeatLabel: repeatLabel(reminder.recurrenceRules?.first)
        )
    }

    /// The system app's short repeat names. Intervals other than one read as Custom.
    static func repeatLabel(_ rule: EKRecurrenceRule?) -> String? {
        guard let rule else { return nil }
        guard rule.interval == 1, rule.daysOfTheWeek == nil, rule.daysOfTheMonth == nil else {
            return String(localized: "Custom")
        }
        switch rule.frequency {
        case .daily: return String(localized: "Daily")
        case .weekly: return String(localized: "Weekly")
        case .monthly: return String(localized: "Monthly")
        case .yearly: return String(localized: "Yearly")
        @unknown default: return String(localized: "Custom")
        }
    }

    private func rebuildSpans() {
        let calendar = calendar
        var result: [String: ReminderSpan] = [:]
        result.reserveCapacity(items.count)
        for item in items {
            if let span = ReminderRules.span(for: item.schedule, calendar: calendar) {
                result[item.id] = span
            }
        }
        spans = result
    }

    // MARK: Queries

    func list(_ id: String) -> ReminderList? {
        lists.first { $0.id == id }
    }

    var defaultListID: String? {
        eventStore.defaultCalendarForNewReminders()?.calendarIdentifier
    }

    func items(in smartList: SmartList) -> [ReminderItem] {
        let calendar = calendar
        let matched = items.filter { item in
            ReminderRules.matches(
                item,
                span: spans[item.id],
                smartList: smartList,
                now: now,
                calendar: calendar,
                ignoringCompletion: lingeringIDs.contains(item.id)
            )
        }
        return ReminderRules.sorted(matched, for: smartList, calendar: calendar)
    }

    func count(of smartList: SmartList) -> Int {
        let calendar = calendar
        return items.reduce(0) { total, item in
            let matched = ReminderRules.matches(
                item, span: spans[item.id], smartList: smartList, now: now, calendar: calendar
            )
            return matched ? total + 1 : total
        }
    }

    func items(inList listID: String, includeCompleted: Bool) -> [ReminderItem] {
        let matched = items.filter { item in
            item.listID == listID && (includeCompleted || !item.isCompleted || lingeringIDs.contains(item.id))
        }
        return ReminderRules.sortedForList(matched)
    }

    func incompleteCount(inList listID: String) -> Int {
        items.reduce(0) { $1.listID == listID && !$1.isCompleted ? $0 + 1 : $0 }
    }

    func completedCount(inList listID: String) -> Int {
        items.reduce(0) { $1.listID == listID && $1.isCompleted ? $0 + 1 : $0 }
    }

    func searchResults(_ query: String) -> [ReminderItem] {
        let matched = items.filter { item in
            (!item.isCompleted || lingeringIDs.contains(item.id)) && ReminderRules.matches(item, search: query)
        }
        return ReminderRules.sortedForList(matched)
    }

    func phase(of item: ReminderItem) -> ReminderPhase? {
        guard let span = spans[item.id] else { return nil }
        return ReminderRules.phase(of: span, now: now)
    }

    // MARK: Writing reminders

    private func reminder(_ id: String) throws -> EKReminder {
        guard let reminder = eventStore.calendarItem(withIdentifier: id) as? EKReminder,
              reminder.refresh() else {
            throw ReminderStoreError.reminderNotFound
        }
        return reminder
    }

    private func writableCalendar(_ id: String?) throws -> EKCalendar {
        let calendar = id.flatMap { eventStore.calendar(withIdentifier: $0) } ?? eventStore.defaultCalendarForNewReminders()
        guard let calendar else { throw ReminderStoreError.listNotFound }
        guard calendar.allowsContentModifications else { throw ReminderStoreError.listNotWritable }
        return calendar
    }

    @discardableResult
    func createReminder(
        title: String,
        notes: String? = nil,
        listID: String?,
        schedule: ReminderSchedule,
        undoManager: UndoManager?
    ) -> String? {
        do {
            let reminder = EKReminder(eventStore: eventStore)
            reminder.calendar = try writableCalendar(listID)
            reminder.title = title
            if let notes, !notes.isEmpty {
                reminder.notes = notes
            }
            reminder.startDateComponents = storedStart(schedule.start, due: schedule.due)
            reminder.dueDateComponents = ReminderRules.forStorage(schedule.due, calendar: calendar)
            Self.syncDueAlarm(of: reminder, previousDue: nil, calendar: calendar)
            try eventStore.save(reminder, commit: true)
            let id = reminder.calendarItemIdentifier
            upsert(Self.makeItem(reminder))
            undoManager?.registerUndo(withTarget: self) { store in
                store.deleteReminders([id], undoManager: undoManager)
            }
            undoManager?.setActionName(String(localized: "New Reminder"))
            return id
        } catch {
            report(error)
            return nil
        }
    }

    // With a timed deadline EventKit stores a day-only start at midnight. Supply
    // midnight in the same zone so EventKit also retains the deadline's zone.
    private func storedStart(_ start: DateComponents?, due: DateComponents?) -> DateComponents? {
        guard var start, start.hour == nil, due?.hour != nil else {
            return ReminderRules.forStorage(start, calendar: calendar)
        }
        start.hour = 0
        start.minute = 0
        start.timeZone = due?.timeZone ?? calendar.timeZone
        return start
    }

    /// Writes only the changed fields and keeps every other field of the system record.
    @discardableResult
    func apply(_ changes: ReminderChanges, to id: String, undoManager: UndoManager?, actionName: String? = nil) -> Bool {
        guard !changes.isEmpty else { return true }
        do {
            let reminder = try reminder(id)
            var inverse = ReminderChanges()
            let previousDue = reminder.dueDateComponents

            if let title = changes.title, title != reminder.title {
                inverse.title = reminder.title ?? ""
                reminder.title = title
            }
            if let notes = changes.notes, notes != reminder.notes {
                inverse.notes = .some(reminder.notes)
                reminder.notes = notes
            }
            if let url = changes.url, url != reminder.url {
                inverse.url = .some(reminder.url)
                reminder.url = url
            }
            if changes.start != nil || changes.due != nil {
                let previousStart = ReminderRules.normalizedStart(reminder.startDateComponents, due: previousDue)
                let start = changes.start ?? previousStart
                let due = changes.due ?? previousDue
                // A system-generated start must follow the edited deadline.
                let startChanged = !ReminderRules.sameValue(start, previousStart)
                let dueChanged = !ReminderRules.sameValue(due, previousDue)
                if startChanged || (dueChanged && start?.hour == nil) {
                    inverse.start = .some(previousStart)
                    reminder.startDateComponents = storedStart(start, due: due)
                }
                if dueChanged {
                    inverse.due = .some(previousDue)
                    reminder.dueDateComponents = ReminderRules.forStorage(due, calendar: calendar)
                    Self.syncDueAlarm(of: reminder, previousDue: previousDue, calendar: calendar)
                }
            }
            if let priority = changes.priority, priority != reminder.priority {
                inverse.priority = reminder.priority
                reminder.priority = priority
            }
            if let listID = changes.listID, listID != reminder.calendar?.calendarIdentifier {
                let target = try writableCalendar(listID)
                guard target.source?.sourceIdentifier == reminder.calendar?.source?.sourceIdentifier else {
                    throw ReminderStoreError.differentAccount
                }
                inverse.listID = reminder.calendar?.calendarIdentifier
                reminder.calendar = target
            }
            if let isCompleted = changes.isCompleted, isCompleted != reminder.isCompleted {
                inverse.isCompleted = reminder.isCompleted
                reminder.isCompleted = isCompleted
            }
            guard !inverse.isEmpty else { return true }

            try eventStore.save(reminder, commit: true)
            upsert(Self.makeItem(reminder))
            undoManager?.registerUndo(withTarget: self) { store in
                store.apply(inverse, to: id, undoManager: undoManager, actionName: actionName)
            }
            if let actionName { undoManager?.setActionName(actionName) }
            return true
        } catch {
            report(error)
            return false
        }
    }

    func setCompleted(_ isCompleted: Bool, ids: [String], undoManager: UndoManager?) {
        let name = isCompleted ? String(localized: "Mark as Completed") : String(localized: "Mark as Incomplete")
        undoManager?.beginUndoGrouping()
        for id in ids {
            if apply(ReminderChanges(isCompleted: isCompleted), to: id, undoManager: undoManager, actionName: name),
               isCompleted {
                linger(id)
            }
        }
        // Name the group before closing it. Naming with no open group raises an exception.
        undoManager?.setActionName(name)
        undoManager?.endUndoGrouping()
    }

    func deleteReminders(_ ids: [String], undoManager: UndoManager?) {
        do {
            var removed: [ReminderSnapshot] = []
            for id in ids {
                guard let reminder = eventStore.calendarItem(withIdentifier: id) as? EKReminder else { continue }
                removed.append(ReminderSnapshot(reminder))
                try eventStore.remove(reminder, commit: false)
            }
            try eventStore.commit()
            let removedIDs = Set(ids)
            items.removeAll { removedIDs.contains($0.id) }
            guard !removed.isEmpty else { return }
            undoManager?.registerUndo(withTarget: self) { store in
                store.restore(removed, undoManager: undoManager)
            }
            undoManager?.setActionName(String(localized: "Delete"))
        } catch {
            eventStore.reset()
            report(error)
            scheduleReload()
        }
    }

    /// Recreates deleted reminders for undo. The system assigns new identifiers.
    private func restore(_ snapshots: [ReminderSnapshot], undoManager: UndoManager?) {
        do {
            var created: [EKReminder] = []
            for snapshot in snapshots {
                let reminder = EKReminder(eventStore: eventStore)
                reminder.calendar = try writableCalendar(snapshot.listID)
                snapshot.write(to: reminder)
                try eventStore.save(reminder, commit: false)
                created.append(reminder)
            }
            try eventStore.commit()
            created.map(Self.makeItem).forEach(upsert)
            let ids = created.map(\.calendarItemIdentifier)
            undoManager?.registerUndo(withTarget: self) { store in
                store.deleteReminders(ids, undoManager: undoManager)
            }
            undoManager?.setActionName(String(localized: "Delete"))
        } catch {
            eventStore.reset()
            report(error)
            scheduleReload()
        }
    }

    /// Keeps the due-time notification in step with the due date, as the system app does.
    /// - Removes alarms that fired at the previous due time.
    /// - Adds one at the new due time when the reminder had a matching alarm or no alarms at all.
    static func syncDueAlarm(of reminder: EKReminder, previousDue: DateComponents?, calendar: Calendar) {
        var removedMatching = false
        if let previousDue, ReminderRules.hasTime(previousDue),
           let previousDate = ReminderRules.date(from: previousDue, calendar: calendar) {
            for alarm in reminder.alarms ?? [] where alarm.absoluteDate == previousDate && alarm.structuredLocation == nil {
                reminder.removeAlarm(alarm)
                removedMatching = true
            }
        }
        guard let due = reminder.dueDateComponents, ReminderRules.hasTime(due),
              let dueDate = ReminderRules.date(from: due, calendar: calendar) else { return }
        let remaining = reminder.alarms ?? []
        if remaining.contains(where: { $0.absoluteDate == dueDate }) { return }
        if removedMatching || remaining.isEmpty {
            reminder.addAlarm(EKAlarm(absoluteDate: dueDate))
        }
    }

    private func upsert(_ item: ReminderItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else {
            items.append(item)
        }
    }

    private func linger(_ id: String) {
        lingeringIDs.insert(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.lingeringIDs.remove(id)
        }
    }

    // MARK: Writing lists

    @discardableResult
    func createList(title: String, color: CGColor) -> String? {
        do {
            guard let source = eventStore.defaultCalendarForNewReminders()?.source else {
                throw ReminderStoreError.noDefaultAccount
            }
            let list = EKCalendar(for: .reminder, eventStore: eventStore)
            list.source = source
            list.title = title
            list.cgColor = color
            try eventStore.saveCalendar(list, commit: true)
            lists = makeLists()
            return list.calendarIdentifier
        } catch {
            report(error)
            return nil
        }
    }

    func updateList(_ id: String, title: String, color: CGColor?) {
        do {
            guard let list = eventStore.calendar(withIdentifier: id) else { throw ReminderStoreError.listNotFound }
            guard !list.isImmutable else { throw ReminderStoreError.listNotWritable }
            guard list.title != title || color != nil else { return }
            if list.title != title { list.title = title }
            if let color, list.cgColor != color { list.cgColor = color }
            try eventStore.saveCalendar(list, commit: true)
            lists = makeLists()
        } catch {
            eventStore.reset()
            report(error)
            scheduleReload()
        }
    }

    func deleteList(_ id: String) {
        do {
            guard let list = eventStore.calendar(withIdentifier: id) else { throw ReminderStoreError.listNotFound }
            try eventStore.removeCalendar(list, commit: true)
            lists.removeAll { $0.id == id }
            items.removeAll { $0.listID == id }
        } catch {
            report(error)
            scheduleReload()
        }
    }

    // MARK: System events

    private func observeSystem() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .EKEventStoreChanged, object: eventStore, queue: .main) { [weak self] _ in
            self?.scheduleReload()
        })
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.tick()
        })
        observers.append(center.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
            self?.tick()
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.tick()
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshAccess()
            self?.tick()
        })
    }

    /// Updates `now` at each minute boundary so status changes appear on time.
    private func startClock() {
        let start = calendar.nextDate(
            after: Date(), matching: DateComponents(second: 0), matchingPolicy: .nextTime
        ) ?? Date().addingTimeInterval(60)
        let timer = Timer(fire: start, interval: 60, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func tick() {
        now = Date()
    }

    private func report(_ error: Error) {
        errorMessage = error.localizedDescription
    }
}

/// The fields needed to recreate a deleted reminder.
private struct ReminderSnapshot {
    var listID: String
    var title: String?
    var notes: String?
    var url: URL?
    var start: DateComponents?
    var due: DateComponents?
    var priority: Int
    var isCompleted: Bool
    var completionDate: Date?
    var alarms: [EKAlarm]
    var recurrenceRules: [EKRecurrenceRule]

    init(_ reminder: EKReminder) {
        listID = reminder.calendar?.calendarIdentifier ?? ""
        title = reminder.title
        notes = reminder.notes
        url = reminder.url
        start = reminder.startDateComponents
        due = reminder.dueDateComponents
        priority = reminder.priority
        isCompleted = reminder.isCompleted
        completionDate = reminder.completionDate
        alarms = (reminder.alarms ?? []).compactMap { $0.copy() as? EKAlarm }
        recurrenceRules = (reminder.recurrenceRules ?? []).compactMap { $0.copy() as? EKRecurrenceRule }
    }

    func write(to reminder: EKReminder) {
        reminder.title = title
        reminder.notes = notes
        reminder.url = url
        reminder.startDateComponents = start
        reminder.dueDateComponents = due
        reminder.priority = priority
        alarms.forEach { reminder.addAlarm($0) }
        recurrenceRules.forEach { reminder.addRecurrenceRule($0) }
        reminder.isCompleted = isCompleted
        if let completionDate { reminder.completionDate = completionDate }
    }
}
