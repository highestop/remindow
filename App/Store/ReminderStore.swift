import AppKit
import EventKit

/// A read-only projection. EventKit objects never enter a view or a persistent cache.
@MainActor
final class ReminderStore: ObservableObject {
    enum Phase {
        case needsAccess, denied, loading, failed
        case ready(FocusBoard)
    }

    @Published private(set) var phase: Phase = .loading
    private let events: EKEventStore?
    private var request: Any?
    private var generation = 0
    private var pending: DispatchWorkItem?
    private var observations: [(NotificationCenter, NSObjectProtocol)] = []

    var displayDate: Date {
        if case .ready(let board) = phase { return board.today }
        #if DEBUG
        if events == nil { return PreviewFixtures.referenceDate(in: Calendar(identifier: .gregorian)) }
        #endif
        return Date()
    }

    init() {
        #if DEBUG
        if let preview = PreviewData.phase {
            self.events = nil
            phase = preview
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
            phase = PreviewData.samples
            #endif
            return
        }
        phase = .loading
        events.requestFullAccessToReminders { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    /// Opening an unchanged panel doesn't trigger a fetch. Also handles a missed midnight while asleep.
    func checkEnvironment() {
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
        request = events.fetchReminders(matching: events.predicateForReminders(in: nil)) { [weak self] records in
            let board = records.map { reminders in
                let items = reminders.compactMap { reminder -> ReminderItem? in
                    guard reminder.isCompleted || reminder.dueDateComponents != nil else { return nil }
                    return ReminderItem(reminder)
                }
                return FocusBoard(items: items, now: Date(), calendar: Calendar(identifier: .gregorian))
            }
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.request = nil
                guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
                    self.clearAccess()
                    return
                }
                self.phase = board.map(Phase.ready) ?? .failed
                self.checkEnvironment()
            }
        }
    }
}
