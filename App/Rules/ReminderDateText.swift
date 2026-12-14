import Foundation

/// Formats a reminder's dates for the line under its title.
struct ReminderDateText {
    var calendar: Calendar
    var locale: Locale
    /// Drops the word Today, as the system Today list does, leaving only times.
    var omitToday = false

    init(calendar: Calendar = .current, locale: Locale = .current, omitToday: Bool = false) {
        self.calendar = calendar
        self.locale = locale
        self.omitToday = omitToday
    }

    /// Examples in English: `Today`, `Tomorrow, 18:00`, `Today, 09:00 – 18:00`, `Dec 12 – Fri, Dec 18`.
    func describe(_ schedule: ReminderSchedule, now: Date) -> String? {
        let start = schedule.start.flatMap { moment($0) }
        let due = schedule.due.flatMap { moment($0) }

        switch (start, due) {
        case (nil, nil):
            return nil
        case let (nil, due?):
            let text = label(due, now: now)
            return text.isEmpty ? nil : text
        case let (start?, nil):
            return String(localized: "Starts \(label(start, now: now))")
        case let (start?, due?):
            guard calendar.isDate(start.date, inSameDayAs: due.date) else {
                return "\(label(start, now: now)) – \(label(due, now: now))"
            }
            let day = dayText(start.date, now: now)
            switch (start.hasTime, due.hasTime) {
            case (true, true):
                return join(day, "\(timeText(start.date)) – \(timeText(due.date))")
            case (true, false):
                return String(localized: "\(day), from \(timeText(start.date))")
            case (false, true):
                return join(day, timeText(due.date))
            case (false, false):
                return day.isEmpty ? nil : day
            }
        }
    }

    private struct Moment {
        var date: Date
        var hasTime: Bool
    }

    private func moment(_ components: DateComponents) -> Moment? {
        guard let date = ReminderRules.date(from: components, calendar: calendar) else { return nil }
        return Moment(date: date, hasTime: ReminderRules.hasTime(components))
    }

    private func label(_ moment: Moment, now: Date) -> String {
        let day = dayText(moment.date, now: now)
        return moment.hasTime ? join(day, timeText(moment.date)) : day
    }

    /// Joins a day and a time, such as `Today, 6:00 PM` or `今天 18:00`.
    private func join(_ day: String, _ time: String) -> String {
        day.isEmpty ? time : String(localized: "\(day), \(time)")
    }

    /// `Today`, `Tomorrow`, and `Yesterday` for nearby days, otherwise a short date.
    func dayText(_ date: Date, now: Date) -> String {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let offset = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        // Relative names come from `now`, not the system clock, so they stay correct in tests and after midnight.
        switch offset {
        case 0: return omitToday ? "" : String(localized: "Today")
        case 1: return String(localized: "Tomorrow")
        case -1: return String(localized: "Yesterday")
        default: break
        }
        // Other days use the short numeric date of the user's region, as the system app does.
        let formatter = makeFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    func timeText(_ date: Date) -> String {
        let formatter = makeFormatter()
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from: date)
    }

    private func makeFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        return formatter
    }
}
