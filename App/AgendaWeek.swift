import SwiftUI

let agendaTint = Color(nsColor: NSColor(name: nil) { appearance in
    if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
        return NSColor(srgbRed: 0.45, green: 0.82, blue: 0.72, alpha: 1)
    }
    return NSColor(srgbRed: 0.09, green: 0.39, blue: 0.33, alpha: 1)
})

struct AgendaWeek: View {
    let day: Day
    let today: Day
    let items: [ReminderItem]
    let select: (Day) -> Void
    @Environment(\.calendar) private var calendar

    var body: some View {
        HStack(spacing: 3) {
            ForEach(day.week(firstWeekday: calendar.firstWeekday), id: \.self) { date in
                let count = items.lazy.filter { $0.status(on: date) == .focus }.count
                let selected = day == date
                Button { select(date) } label: {
                    VStack(spacing: 3) {
                        Text(date == today ? "今天" : date.weekdayLabel)
                            .font(.system(size: 11, weight: date == today ? .bold : .medium))
                        Text(verbatim: String(date.day))
                            .font(.system(size: 20, weight: selected ? .bold : .medium, design: .rounded))
                            .monospacedDigit()
                        Circle().frame(width: 4, height: 4).opacity(count > 0 ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .foregroundStyle(selected ? Color.white : date == today ? agendaTint : Color.primary)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 9).fill(Color(red: 0.10, green: 0.39, blue: 0.34))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(date.display) · \(count) 项待办")
                .accessibilityLabel("\(date.display)，\(date.weekdayLabel)，\(count) 项待办")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("agenda.day.\(date.year)-\(date.month)-\(date.day)")
            }
        }
        .padding(4)
        .background(agendaTint.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
    }
}

extension Day {
    var weekdayLabel: String {
        date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
    }
}
