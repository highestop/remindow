#if DEBUG
import AppKit

/// In-memory examples only. Demo sessions never ask for or use a Reminders grant.
@MainActor
enum PreviewData {
    static let enabled = CommandLine.arguments.contains("--demo")

    static func configure() {
        if CommandLine.arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if CommandLine.arguments.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    }

    static func initialState() -> (phase: ReminderStore.Phase, items: [ReminderItem]?)? {
        guard enabled else { return nil }
        if CommandLine.arguments.contains("--denied") { return (.denied, nil) }
        if CommandLine.arguments.contains("--permission") { return (.needsAccess, nil) }
        let sample = sampleState()
        return (sample.phase, sample.items)
    }

    static func sampleState() -> (phase: ReminderStore.Phase, items: [ReminderItem]) {
        let cal = Calendar(identifier: .gregorian)
        let now = PreviewFixtures.referenceDate(in: cal)
        let items = PreviewFixtures.items(
            chinese: Bundle.main.preferredLocalizations.first == "zh-Hans",
            calendar: cal, edgeCases: CommandLine.arguments.contains("--edge-cases")
        )
        return (.ready(FocusBoard(items: items, now: now, calendar: cal)), items)
    }

    /// Marks the in-memory example complete. Recurrence advancement belongs to Reminders and is not simulated.
    static func complete(_ item: ReminderItem, in items: inout [ReminderItem], now: Date) {
        guard let index = items.firstIndex(where: { $0.id == item.id && !$0.isCompleted }) else { return }
        items[index].isCompleted = true
        items[index].completionDate = now
    }
}
#endif
