import SwiftUI

let agendaTint = Color(nsColor: NSColor(name: nil) { appearance in
    if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
        return NSColor(srgbRed: 0.68, green: 0.72, blue: 1, alpha: 1)
    }
    return NSColor(srgbRed: 0.24, green: 0.29, blue: 0.69, alpha: 1)
})

struct FocusMonthCalendar: View {
    let selected: Day
    let today: Day
    let items: [ReminderItem]
    let select: (Day) -> Void

    @Environment(\.calendar) private var systemCalendar
    @UIState private var browsedMonth: Day?

    private let gregorian = Calendar(identifier: .gregorian)
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private static let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: 7)
    private static let selectionFill = Color(red: 0.29, green: 0.34, blue: 0.73)

    private var month: Day {
        browsedMonth ?? Day(components: DateComponents(year: selected.year, month: selected.month, day: 1))!
    }

    var body: some View {
        let month = self.month
        let firstWeekday = systemCalendar.firstWeekday
        let offset = (gregorian.component(.weekday, from: month.date) - firstWeekday + 7) % 7
        let weekdays = (0..<7).map { Self.weekdays[(firstWeekday - 1 + $0) % 7] }
        let days = (gregorian.range(of: .day, in: .month, for: month.date) ?? 1..<1).compactMap { number in
            Day(components: DateComponents(year: month.year, month: month.month, day: number))
        }
        let dueCounts = items.reduce(into: [Day: Int]()) { counts, item in
            guard let due = item.due, due.year == month.year, due.month == month.month,
                  FocusLens.today.matches(item, on: due) else { return }
            counts[due, default: 0] += 1
        }
        VStack(spacing: 7) {
            HStack(spacing: 2) {
                Text(verbatim: "\(month.year) 年 \(month.month) 月")
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.month")
                Spacer(minLength: 0)
                monthButton(by: -1)
                Button("今天") {
                    browsedMonth = nil
                    select(today)
                }
                .buttonStyle(.plain).font(.caption.weight(.medium))
                .padding(.horizontal, 2)
                .help("回到今天").accessibilityIdentifier("calendar.today")
                monthButton(by: 1)
            }
            .padding(.horizontal, 3)

            LazyVGrid(columns: Self.columns, spacing: 1) {
                ForEach(weekdays, id: \.self) { weekday in
                    Text(verbatim: weekday)
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.bottom, 3)
                        .accessibilityHidden(true)
                }
                ForEach(0..<offset, id: \.self) { _ in
                    Color.clear.frame(height: 25).accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { day in
                    dayButton(day, count: dueCounts[day, default: 0])
                }
            }
        }
        .onChange(of: selected) { _, _ in browsedMonth = nil }
    }

    private func monthButton(by direction: Int) -> some View {
        let first = month
        let isBoundary = direction < 0 ? first.year == 1 && first.month == 1 :
            first.year == 9999 && first.month == 12
        let label = direction < 0 ? "上个月" : "下个月"
        return Button {
            if let moved = gregorian.date(byAdding: .month, value: direction, to: first.date) {
                browsedMonth = Day(moved)
            }
        } label: {
            Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 20, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(isBoundary)
        .accessibilityLabel(label).help(label)
        .accessibilityIdentifier(direction < 0 ? "calendar.previous" : "calendar.next")
    }

    private func dayButton(_ day: Day, count: Int) -> some View {
        let isSelected = day == selected
        let isToday = day == today
        return Button { select(day) } label: {
            ZStack {
                if isSelected {
                    Circle().fill(Self.selectionFill)
                } else if isToday {
                    Circle().strokeBorder(agendaTint, lineWidth: 1)
                }
                Text(verbatim: String(day.day))
                    .monospacedDigit().font(.system(size: 12, weight: isSelected || isToday ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .white : isToday ? agendaTint : Color.primary)
                    .offset(y: -1)
                if count > 0 {
                    Circle().fill(isSelected ? Color.white : agendaTint).frame(width: 3, height: 3)
                        .offset(y: 8)
                }
            }
            .frame(width: 24, height: 24)
            .frame(maxWidth: .infinity, minHeight: 25)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(day.display) · \(count) 项当日截止")
        .accessibilityLabel("\(isToday ? "今天，" : "")\(day.display)，\(day.weekdayLabel)，\(count) 项当日截止")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("calendar.day.\(day.year)-\(day.month)-\(day.day)")
    }
}

extension Day {
    var weekdayLabel: String {
        date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
    }
}
