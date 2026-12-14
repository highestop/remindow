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
    static let charcoal  = dynamic(light: (0.145, 0.145, 0.155), dark: (0.860, 0.860, 0.880))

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

    /// Soft, low-saturation translucent top and bottom gradient stops for sidebar tiles,
    /// calibrated against system Reminders on macOS 26/27 so tiles stay calm over the sidebar material.
    func tileGradient(isDark: Bool, isActive: Bool) -> (top: NSColor, bottom: NSColor) {
        let base = nsColor.usingColorSpace(.sRGB) ?? nsColor
        let alphaScale: CGFloat = isActive ? 1.0 : (isDark ? 0.72 : 0.88)

        if isDark {
            if self == .all {
                // Matches `RemindersUICore` `smartListAllColor` in Dark Aqua (neutral charcoal).
                let tint = NSColor(srgbRed: 0.39, green: 0.39, blue: 0.40, alpha: 1)
                return (
                    tint.withAlphaComponent(0.56 * alphaScale),
                    tint.withAlphaComponent(0.68 * alphaScale)
                )
            }
            // Calm, low-glare translucent fill over dark sidebar material.
            let (topAlpha, bottomAlpha, satFactor, brightBoost): (CGFloat, CGFloat, CGFloat, CGFloat)
            switch self {
            case .today:      (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.48, 0.58, 0.78, 0.02)
            case .inProgress: (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.46, 0.56, 0.76, -0.02)
            case .upcoming:   (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.46, 0.56, 0.78, -0.02)
            case .overdue:    (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.48, 0.58, 0.76, -0.02)
            case .all:        (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.56, 0.68, 0.00, 0.00)
            case .completed:  (topAlpha, bottomAlpha, satFactor, brightBoost) = (0.52, 0.62, 0.85, 0.04)
            }
            let adjusted = Self.desaturated(base, saturationFactor: satFactor, brightnessDelta: brightBoost)
            return (
                adjusted.withAlphaComponent(topAlpha * alphaScale),
                adjusted.withAlphaComponent(bottomAlpha * alphaScale)
            )
        } else {
            // Calibrated directly against system Reminders active light tiles
            // (Today #9FB0E8->#92A6E5, Scheduled #D3978B->#CE8A7D, All #6B6B6B->#575757,
            // Completed #959A9E->#868B90) so all six tiles stay calm with crisp white text.
            let (tint, topAlpha, bottomAlpha): (NSColor, CGFloat, CGFloat)
            switch self {
            case .today:
                tint = NSColor(srgbRed: 0.14, green: 0.36, blue: 0.86, alpha: 1)
                topAlpha = 0.42; bottomAlpha = 0.50
            case .inProgress:
                tint = NSColor(srgbRed: 0.78, green: 0.46, blue: 0.12, alpha: 1)
                topAlpha = 0.48; bottomAlpha = 0.56
            case .upcoming:
                tint = NSColor(srgbRed: 0.54, green: 0.30, blue: 0.68, alpha: 1)
                topAlpha = 0.46; bottomAlpha = 0.54
            case .overdue:
                tint = NSColor(srgbRed: 0.74, green: 0.24, blue: 0.18, alpha: 1)
                topAlpha = 0.48; bottomAlpha = 0.56
            case .all:
                tint = NSColor(srgbRed: 0.18, green: 0.18, blue: 0.19, alpha: 1)
                topAlpha = 0.68; bottomAlpha = 0.76
            case .completed:
                tint = NSColor(srgbRed: 0.36, green: 0.40, blue: 0.44, alpha: 1)
                topAlpha = 0.60; bottomAlpha = 0.69
            }
            return (
                tint.withAlphaComponent(topAlpha * alphaScale),
                tint.withAlphaComponent(bottomAlpha * alphaScale)
            )
        }
    }

    private static func desaturated(_ color: NSColor, saturationFactor: CGFloat, brightnessDelta: CGFloat) -> NSColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let newS = max(0, min(1, s * saturationFactor))
        let newB = max(0, min(1, b + brightnessDelta))
        return NSColor(hue: h, saturation: newS, brightness: newB, alpha: a)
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
        case .all:
            return ReminderSchedule()
        case .overdue, .completed:
            return nil
        }
    }
}
