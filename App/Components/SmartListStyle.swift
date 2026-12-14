import AppKit
import SwiftUI

/// Adaptive colors matching macOS Reminders (`RemindersUICore`) in light and dark appearance.
enum RemindersPalette {
    static func dynamic(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        }
    }

    static let red       = dynamic(light: (1.000, 0.231, 0.188), dark: (1.000, 0.271, 0.227))
    static let orange    = dynamic(light: (1.000, 0.584, 0.000), dark: (1.000, 0.624, 0.039))
    static let yellow    = dynamic(light: (1.000, 0.800, 0.000), dark: (1.000, 0.839, 0.039))
    static let green     = dynamic(light: (0.098, 0.780, 0.349), dark: (0.188, 0.820, 0.357))
    static let lightBlue = dynamic(light: (0.318, 0.667, 0.949), dark: (0.471, 0.765, 1.000))
    static let blue      = dynamic(light: (0.000, 0.478, 1.000), dark: (0.039, 0.518, 1.000))
    static let indigo    = dynamic(light: (0.345, 0.337, 0.839), dark: (0.369, 0.361, 0.902))
    static let pink      = dynamic(light: (0.918, 0.259, 0.416), dark: (1.000, 0.310, 0.475))
    static let purple    = dynamic(light: (0.753, 0.467, 0.859), dark: (0.835, 0.498, 0.961))
    static let brown     = dynamic(light: (0.616, 0.522, 0.388), dark: (0.788, 0.651, 0.459))
    static let gray      = dynamic(light: (0.357, 0.404, 0.439), dark: (0.447, 0.494, 0.529))
    static let rose      = dynamic(light: (0.851, 0.651, 0.624), dark: (0.922, 0.710, 0.682))
    static let charcoal  = dynamic(light: (0.145, 0.145, 0.155), dark: (0.388, 0.388, 0.400))

    /// Subtle neutral row selection fills from `RemindersUICore` (`focusedRowSelectionColor` / `unfocusedRowSelectionColor`).
    static let focusedRowSelection = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark ? NSColor(white: 1, alpha: 0.15) : NSColor(white: 0, alpha: 0.08)
    }
    static let unfocusedRowSelection = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.05)
    }
}

/// Shared SF Pro / SF Pro Rounded fonts matching system Reminders.
enum RemindersFont {
    static func rounded(size: CGFloat, weight: NSFont.Weight, monospacedDigits: Bool = false) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        var descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
        if monospacedDigits {
            let feature: [NSFontDescriptor.FeatureKey: Int] = [
                .typeIdentifier: kNumberSpacingType,
                .selectorIdentifier: kMonospacedNumbersSelector,
            ]
            descriptor = descriptor.addingAttributes([.featureSettings: [feature]])
        }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    static func system(size: CGFloat, weight: NSFont.Weight, monospacedDigits: Bool = false) -> NSFont {
        if monospacedDigits {
            return NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }
}

/// Name, glyph, and color for each smart list. The sidebar tile and the list title share these values.
extension SmartList {
    var title: LocalizedStringKey {
        switch self {
        case .today: return "Today"
        case .inProgress: return "In Progress"
        case .upcoming: return "Not Started"
        case .overdue: return "Overdue"
        case .all: return "All"
        case .completed: return "Completed"
        }
    }

    var titleText: String {
        switch self {
        case .today: return String(localized: "Today")
        case .inProgress: return String(localized: "In Progress")
        case .upcoming: return String(localized: "Not Started")
        case .overdue: return String(localized: "Overdue")
        case .all: return String(localized: "All")
        case .completed: return String(localized: "Completed")
        }
    }

    /// Vivid accent color used for the detail page header, matching system Reminders.
    var nsColor: NSColor {
        switch self {
        case .today: return RemindersPalette.blue
        case .inProgress: return RemindersPalette.orange
        case .upcoming: return RemindersPalette.purple
        case .overdue: return RemindersPalette.red
        case .all: return RemindersPalette.charcoal
        case .completed: return RemindersPalette.gray
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    /// Use the same soft tile colors over light and dark sidebar materials.
    /// The charcoal tile has a darker variant in Dark Aqua.
    func tileGradient(isDark: Bool, isActive: Bool) -> (top: NSColor, bottom: NSColor) {
        let stops: (Int, Int)
        switch self {
        case .today:      stops = (0x94B9F2, 0x709FE8)
        case .inProgress: stops = (0xF1B572, 0xDF923F)
        case .upcoming:   stops = (0xC3A0DB, 0xAC7CCA)
        case .overdue:    stops = (0xF69791, 0xEA726D)
        case .completed:  stops = (0x9CA4A8, 0x7E898E)
        case .all:        stops = isDark ? (0x5B5B5B, 0x383838) : (0x777777, 0x505050)
        }

        func color(_ value: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(value >> 16) / 255,
                green: CGFloat((value >> 8) & 0xff) / 255,
                blue: CGFloat(value & 0xff) / 255,
                alpha: isActive ? 1 : (isDark ? 0.72 : 0.88)
            )
        }
        return (color(stops.0), color(stops.1))
    }

    /// `nil` for Today, which draws the current day number instead.
    var symbol: String? {
        switch self {
        case .today: return nil
        case .inProgress: return "clock"
        case .upcoming: return "calendar"
        case .overdue: return "exclamationmark.circle"
        case .all: return "tray.fill"
        case .completed: return "checkmark"
        }
    }

    /// Whether a reminder can be added while this list is showing, and the dates it starts with.
    func newReminderSchedule(now: Date, calendar: Calendar) -> ReminderSchedule? {
        switch self {
        case .today, .inProgress:
            return ReminderSchedule(due: calendar.dateComponents([.year, .month, .day], from: now))
        case .upcoming:
            let tomorrow = ReminderRules.nextDay(after: now, calendar: calendar)
            return ReminderSchedule(due: calendar.dateComponents([.year, .month, .day], from: tomorrow))
        case .all:
            return ReminderSchedule()
        case .overdue, .completed:
            return nil
        }
    }
}
