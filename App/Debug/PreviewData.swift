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

    static var phase: ReminderStore.Phase? {
        guard enabled else { return nil }
        if CommandLine.arguments.contains("--denied") { return .denied }
        if CommandLine.arguments.contains("--permission") { return .needsAccess }
        return samples
    }

    static var samples: ReminderStore.Phase {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        let args = CommandLine.arguments
        let items = args.contains("--empty") ? [] : PreviewFixtures.items(
            chinese: Bundle.main.preferredLocalizations.first == "zh-Hans",
            calendar: cal, edgeCases: args.contains("--edge-cases")
        )
        return .ready(FocusBoard(items: items, now: now, calendar: cal))
    }
}
#endif
