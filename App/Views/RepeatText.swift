import Foundation

extension RepeatRule {
    var summary: String {
        switch frequency {
        case .daily: interval == 1 ? String(localized: "Daily") : String(localized: "Every \(interval) days")
        case .weekly: interval == 1 ? String(localized: "Weekly") : String(localized: "Every \(interval) weeks")
        case .monthly: interval == 1 ? String(localized: "Monthly") : String(localized: "Every \(interval) months")
        case .yearly: interval == 1 ? String(localized: "Yearly") : String(localized: "Every \(interval) years")
        }
    }

    var detail: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        let names = calendar.shortStandaloneWeekdaySymbols
        let monthNames = calendar.shortStandaloneMonthSymbols
        var parts = [summary]

        func ordinal(_ number: Int) -> String {
            if number == -1 { return String(localized: "last") }
            let rank = NumberFormatter.localizedString(from: NSNumber(value: number.magnitude), number: .ordinal)
            return number < 0 ? String(localized: "\(rank) to last") : rank
        }

        func append(_ values: [String]) {
            if !values.isEmpty { parts.append(values.formatted(.list(type: .and, width: .short))) }
        }

        append(months.compactMap { (1...monthNames.count).contains($0) ? monthNames[$0 - 1] : nil })
        append(weeks.map { String(localized: "\(ordinal($0)) week of the year") })
        append(yearDays.map { String(localized: "\(ordinal($0)) day of the year") })
        append(monthDays.map { String(localized: "\(ordinal($0)) day of the month") })
        append(weekdays.compactMap { weekday in
            guard (1...names.count).contains(weekday.day) else { return nil }
            let name = names[weekday.day - 1]
            guard weekday.ordinal != 0 else { return name }
            return String(localized: "repeat.weekday", defaultValue: "\(ordinal(weekday.ordinal)) \(name)")
        })
        append(positions.map { String(localized: "\(ordinal($0)) match") })
        if (1...names.count).contains(firstWeekday) {
            parts.append(String(localized: "Week starts on \(names[firstWeekday - 1])"))
        }
        if let end {
            parts.append(String(localized: "Until \(end.formatted(date: .abbreviated, time: .omitted))"))
        } else if count > 0 {
            parts.append(count == 1 ? String(localized: "Once") : String(localized: "\(count) occurrences"))
        }
        return parts.joined(separator: " · ")
    }
}
