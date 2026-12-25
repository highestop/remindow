import AppKit
import EventKit

private struct EventStoreBox: @unchecked Sendable {
    let store: EKEventStore
}

/// EventKit projection and completion bridge. EventKit objects never enter a view or a persistent cache.
@MainActor
final class ReminderStore: ObservableObject {
    enum Phase {
        case needsAccess, denied, loading, failed
        case ready(FocusBoard)
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var completingIDs: Set<String> = []
    @Published private(set) var completionError: String?
    private let events: EKEventStore?
    private let writeQueue = DispatchQueue(label: "com.highestop.remindow.write", qos: .userInitiated)
    private var request: Any?
    private var generation = 0
    private var pending: DispatchWorkItem?
    private var savingIDs: Set<String> = []
    private var observations: [(NotificationCenter, NSObjectProtocol)] = []
    #if DEBUG
    private var demoItems: [ReminderItem]?
    private var demoLists: [ReminderList] = []
    #endif

    var displayDate: Date {
        if case .ready(let board) = phase { return board.today }
        #if DEBUG
        if events == nil { return PreviewFixtures.referenceDate(in: Calendar(identifier: .gregorian)) }
        #endif
        return Date()
    }

    init() {
        #if DEBUG
        if let preview = PreviewData.initialState() {
            self.events = nil
            demoItems = preview.items
            demoLists = preview.lists
            phase = preview.phase
            return
        }
        #endif
        let events = EKEventStore()
        self.events = events
        observe(.EKEventStoreChanged, object: events) { $0.scheduleReload() }
        observe(.NSCalendarDayChanged) { $0.checkEnvironment() }
        observe(.NSSystemTimeZoneDidChange) { $0.checkEnvironment() }
        observe(.NSSystemClockDidChange) { $0.checkEnvironment() }
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter) { $0.checkEnvironment() }
        observe(NSApplication.didBecomeActiveNotification) { $0.checkEnvironment() }
        reload()
    }

    deinit {
        pending?.cancel()
        if let request { events?.cancelFetchRequest(request) }
        for (center, token) in observations { center.removeObserver(token) }
    }

    private func observe(_ name: Notification.Name, center: NotificationCenter = .default,
                         object: Any? = nil, action: @escaping @MainActor (ReminderStore) -> Void) {
        let token = center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observations.append((center, token))
    }

    func requestAccess() {
        guard let events else {
            #if DEBUG
            let samples = PreviewData.sampleState()
            demoItems = samples.items
            demoLists = samples.lists
            phase = samples.phase
            #endif
            return
        }
        phase = .loading
        events.requestFullAccessToReminders { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    /// Mark an incomplete reminder complete in Reminders so EventKit records completion and any next cycle.
    func complete(_ item: ReminderItem) {
        guard !item.isCompleted, item.canComplete, !completingIDs.contains(item.id) else { return }
        completionError = nil
        guard let events else {
            #if DEBUG
            guard var items = demoItems else { return }
            let cal = Calendar(identifier: .gregorian)
            let now = PreviewFixtures.referenceDate(in: cal)
            PreviewData.complete(item, in: &items, now: now)
            demoItems = items
            phase = .ready(FocusBoard(items: items, lists: demoLists, now: now, calendar: cal))
            #endif
            return
        }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            clearAccess()
            return
        }
        let id = item.id
        let expectedDue = item.due
        let box = EventStoreBox(store: events)
        savingIDs.insert(id)
        completingIDs.insert(id)
        writeQueue.async { [weak self] in
            enum Outcome { case saved, stale, failed }
            let store = box.store
            let outcome: Outcome
            if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
                if reminder.isCompleted || reminder.dueDateComponents != expectedDue {
                    outcome = .stale
                } else if reminder.calendar?.allowsContentModifications != true {
                    outcome = .failed
                } else {
                    reminder.isCompleted = true
                    do {
                        try store.save(reminder, commit: true)
                        outcome = .saved
                    } catch {
                        reminder.reset()
                        outcome = .failed
                    }
                }
            } else {
                outcome = .stale
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.savingIDs.remove(id)
                switch outcome {
                case .saved, .stale:
                    self.reload()
                case .failed:
                    self.completingIDs.remove(id)
                    self.completionError = String(localized: "Couldn’t complete reminder")
                    self.reload()
                }
            }
        }
    }

    /// Opening an unchanged panel doesn't trigger a fetch. Also handles a missed midnight while asleep.
    func checkEnvironment() {
        completionError = nil
        guard events != nil else { return }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            clearAccess()
            return
        }
        switch phase {
        case .needsAccess, .denied: reload()
        case .ready(let board):
            if board.calendar.timeZone != TimeZone.current || !board.calendar.isDateInToday(board.today) {
                reload()
            }
        default: break
        }
    }

    private func invalidate() {
        pending?.cancel()
        pending = nil
        generation += 1
        if let request { events?.cancelFetchRequest(request) }
        request = nil
    }

    private func clearAccess() {
        invalidate()
        savingIDs.removeAll()
        completingIDs.removeAll()
        completionError = nil
        phase = EKEventStore.authorizationStatus(for: .reminder) == .notDetermined ? .needsAccess : .denied
    }

    private func scheduleReload() {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            clearAccess()
            return
        }
        invalidate()
        let work = DispatchWorkItem { [weak self] in self?.reload() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    func reload() {
        guard let events else { return }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            clearAccess()
            return
        }
        invalidate()
        switch phase {
        case .ready: break
        default: phase = .loading
        }
        let token = generation
        let box = EventStoreBox(store: events)
        request = events.fetchReminders(matching: events.predicateForReminders(in: nil)) { [weak self] records in
            let lists = box.store.calendars(for: .reminder).map(ReminderList.init)
            let board = records.map { reminders in
                let items = reminders.map(ReminderItem.init)
                return FocusBoard(items: items, lists: lists, now: Date(), calendar: Calendar(identifier: .gregorian))
            }
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.request = nil
                guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
                    self.clearAccess()
                    return
                }
                self.completingIDs.formIntersection(self.savingIDs)
                self.phase = board.map(Phase.ready) ?? .failed
                self.checkEnvironment()
            }
        }
    }
}
