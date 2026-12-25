import AppKit
import EventKit

extension ReminderList {
    init(_ calendar: EKCalendar) {
        let source = calendar.source
        var color: (red: Double, green: Double, blue: Double)?
        if let cgColor = calendar.cgColor,
           let rgb = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) {
            color = (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        }
        self.init(
            id: calendar.calendarIdentifier,
            title: calendar.title,
            account: source?.sourceType == .local ? "" : (source?.title ?? ""),
            color: color
        )
    }
}

extension ReminderItem {
    init(_ reminder: EKReminder) {
        let source = reminder.calendar?.source
        self.init(id: reminder.calendarItemIdentifier,
                  title: reminder.title ?? "",
                  due: reminder.dueDateComponents,
                  rules: reminder.recurrenceRules?.compactMap(RepeatRule.init) ?? [],
                  isCompleted: reminder.isCompleted,
                  completionDate: reminder.completionDate,
                  creationDate: reminder.creationDate,
                  list: reminder.calendar?.title ?? "",
                  account: source?.sourceType == .local ? "" : (source?.title ?? ""),
                  canComplete: reminder.calendar?.allowsContentModifications ?? false,
                  priority: reminder.priority,
                  notes: reminder.notes,
                  url: reminder.url,
                  location: reminder.location,
                  alarms: reminder.alarms?.map(Self.alarmText) ?? [],
                  listID: reminder.calendar?.calendarIdentifier ?? "")
        if let cgColor = reminder.calendar?.cgColor,
           let rgb = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) {
            color = (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        }
    }

    private static func alarmText(_ alarm: EKAlarm) -> String {
        if let place = alarm.structuredLocation {
            let name = place.title ?? String(localized: "Location")
            return alarm.proximity == .leave ? String(localized: "Leaving \(name)") : String(localized: "Arriving at \(name)")
        }
        if let date = alarm.absoluteDate {
            return date.formatted(date: .abbreviated, time: .shortened)
        }
        let offset = alarm.relativeOffset
        if offset == 0 { return String(localized: "At the scheduled time") }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.day, .hour, .minute, .second]
        let value = formatter.string(from: abs(offset)) ?? "\(abs(offset)) s"
        return offset < 0 ? String(localized: "\(value) before") : String(localized: "\(value) after")
    }
}

extension RepeatRule {
    init?(_ rule: EKRecurrenceRule) {
        let frequency: Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return nil
        }
        self.init(frequency: frequency,
                  interval: rule.interval,
                  weekdays: rule.daysOfTheWeek?.map { Weekday(day: $0.dayOfTheWeek.rawValue, ordinal: $0.weekNumber) } ?? [],
                  monthDays: rule.daysOfTheMonth?.map(\.intValue) ?? [],
                  months: rule.monthsOfTheYear?.map(\.intValue) ?? [],
                  weeks: rule.weeksOfTheYear?.map(\.intValue) ?? [],
                  yearDays: rule.daysOfTheYear?.map(\.intValue) ?? [],
                  positions: rule.setPositions?.map(\.intValue) ?? [],
                  firstWeekday: rule.firstDayOfTheWeek,
                  end: rule.recurrenceEnd?.endDate,
                  count: rule.recurrenceEnd?.occurrenceCount ?? 0)
    }
}
