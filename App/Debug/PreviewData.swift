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

    static func initialState() -> (phase: ReminderStore.Phase, items: [ReminderItem]?, lists: [ReminderList])? {
        guard enabled else { return nil }
        if CommandLine.arguments.contains("--denied") { return (.denied, nil, []) }
        if CommandLine.arguments.contains("--permission") { return (.needsAccess, nil, []) }
        let sample = sampleState()
        return (sample.phase, sample.items, sample.lists)
    }

    static func sampleState() -> (phase: ReminderStore.Phase, items: [ReminderItem], lists: [ReminderList]) {
        let cal = Calendar(identifier: .gregorian)
        let now = PreviewFixtures.referenceDate(in: cal)
        let chinese = Bundle.main.preferredLocalizations.first == "zh-Hans"
        let edgeCases = CommandLine.arguments.contains("--edge-cases")
        let items = PreviewFixtures.items(chinese: chinese, calendar: cal, edgeCases: edgeCases)
        let lists = PreviewFixtures.lists(chinese: chinese, edgeCases: edgeCases)
        return (.ready(FocusBoard(items: items, lists: lists, now: now, calendar: cal)), items, lists)
    }

    /// Marks the in-memory example complete. Recurrence advancement belongs to Reminders and is not simulated.
    static func complete(_ item: ReminderItem, in items: inout [ReminderItem], now: Date) {
        guard let index = items.firstIndex(where: { $0.id == item.id && !$0.isCompleted }) else { return }
        items[index].isCompleted = true
        items[index].completionDate = now
    }
}
#endif
