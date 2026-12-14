import SwiftUI

/// Name, glyph, and color for each smart list. The sidebar tile and the list title share these values.
extension SmartList {
    var title: LocalizedStringKey {
        switch self {
        case .today: return "Today"
        case .inProgress: return "In Progress"
        case .upcoming: return "Not Started"
        case .overdue: return "Overdue"
        case .completed: return "Completed"
        }
    }

    var titleText: String {
        switch self {
        case .today: return String(localized: "Today")
        case .inProgress: return String(localized: "In Progress")
        case .upcoming: return String(localized: "Not Started")
        case .overdue: return String(localized: "Overdue")
        case .completed: return String(localized: "Completed")
        }
    }

    var color: Color {
        switch self {
        case .today: return Color(nsColor: .systemBlue)
        case .inProgress: return Color(nsColor: .systemOrange)
        case .upcoming: return Color(nsColor: .systemPurple)
        case .overdue: return Color(nsColor: .systemRed)
        case .completed: return Color(nsColor: .systemGray)
        }
    }

    /// `nil` for Today, which draws the current day number instead.
    var symbol: String? {
        switch self {
        case .today: return nil
        case .inProgress: return "clock"
        case .upcoming: return "calendar"
        case .overdue: return "exclamationmark.circle"
        case .completed: return "checkmark"
        }
    }

    /// The system Completed tile shows no count.
    var showsCount: Bool { self != .completed }

    /// Whether a reminder can be added while this list is showing, and the dates it starts with.
    func newReminderSchedule(now: Date, calendar: Calendar) -> ReminderSchedule? {
        switch self {
        case .today, .inProgress:
            return ReminderSchedule(due: calendar.dateComponents([.year, .month, .day], from: now))
        case .upcoming:
            let tomorrow = ReminderRules.nextDay(after: now, calendar: calendar)
            return ReminderSchedule(due: calendar.dateComponents([.year, .month, .day], from: tomorrow))
        case .overdue, .completed:
            return nil
        }
    }
}
