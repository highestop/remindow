import SwiftUI

struct FocusWeekStrip: View {
    let selected: Day
    let today: Day
    let items: [ReminderItem]
    let select: (Day) -> Void

    @Environment(\.calendar) private var systemCalendar
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    var body: some View {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: selected.date)
        let startOffset = (weekday - systemCalendar.firstWeekday + 7) % 7
        let days = (0..<7).compactMap { selected.shiftedDay($0 - startOffset) }
        let counts = items.reduce(into: [Day: Int]()) { result, item in
            if let due = item.due, days.contains(due), !item.isCompleted {
                result[due, default: 0] += 1
            }
        }
        HStack(spacing: ReminderDesign.Space.xSmall) {
            stepButton(-1)
            HStack(spacing: ReminderDesign.Space.xSmall) {
                ForEach(days, id: \.self) { day in
                    dayButton(day, count: counts[day, default: 0])
                }
            }
            stepButton(1)
        }
        .padding(ReminderDesign.Space.xSmall)
        .reminderPanel()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("一周截止事项")
    }

    private func stepButton(_ step: Int) -> some View {
        let target = selected.shiftedDay(step * 7)
        let title = step < 0 ? "上一周" : "下一周"
        return ReminderIconButton(title: title, symbol: step < 0 ? "chevron.left" : "chevron.right") {
            if let target { select(target) }
        }
        .disabled(target == nil)
        .accessibilityIdentifier(step < 0 ? "agenda.previousWeek" : "agenda.nextWeek")
    }

    private func dayButton(_ day: Day, count: Int) -> some View {
        let active = day == selected
        let isToday = day == today
        return Button { select(day) } label: {
            VStack(spacing: 2) {
                Text(day.weekdayLabel)
                    .font(ReminderDesign.TypeStyle.micro).foregroundStyle(.secondary)
                ReminderDayNumber(day: day, isToday: isToday, isSelected: active)
                Capsule()
                    .fill(count > 0 ? ReminderDesign.accent : .clear)
                    .frame(width: differentiate ? 8 : 4, height: 3)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .reminderSelection(active)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(isToday ? "今天，" : "")\(day.display)，\(day.weekdayLabel)，\(count) 项待办")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("\(day.display) · \(count) 项待办")
        .accessibilityIdentifier("agenda.day.\(day.year)-\(day.month)-\(day.day)")
    }
}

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
                    .font(ReminderDesign.TypeStyle.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.month")
                Spacer(minLength: 0)
                ReminderDateNavigation(previousDisabled: month.year == 1 && month.month == 1,
                                       nextDisabled: month.year == 9999 && month.month == 12,
                                       previousID: "calendar.previous", todayID: "calendar.today", nextID: "calendar.next",
                                       step: moveMonth) {
                    browsedMonth = nil
                    select(today)
                }
            }

            LazyVGrid(columns: Self.columns, spacing: 1) {
                ForEach(weekdays, id: \.self) { weekday in
                    Text(verbatim: weekday)
                        .font(ReminderDesign.TypeStyle.micro).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.bottom, 3)
                        .accessibilityHidden(true)
                }
                ForEach(0..<offset, id: \.self) { _ in
                    Color.clear.frame(height: 33).accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { day in
                    dayButton(day, count: dueCounts[day, default: 0])
                }
            }
        }
        .onChange(of: selected) { _, _ in browsedMonth = nil }
    }

    private func moveMonth(_ direction: Int) {
        if let moved = gregorian.date(byAdding: .month, value: direction, to: month.date) {
            browsedMonth = Day(moved)
        }
    }

    private func dayButton(_ day: Day, count: Int) -> some View {
        let isSelected = day == selected
        let isToday = day == today
        return Button { select(day) } label: {
            VStack(spacing: 1) {
                ReminderDayNumber(day: day, isToday: isToday, isSelected: isSelected)
                Capsule().fill(count > 0 ? ReminderDesign.accent : .clear).frame(width: 4, height: 3)
            }
            .frame(maxWidth: .infinity, minHeight: 33)
            .reminderSelection(isSelected)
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
    func shiftedDay(_ offset: Int) -> Day? {
        let calendar = Calendar(identifier: .gregorian)
        guard let date = calendar.date(byAdding: .day, value: offset, to: self.date) else { return nil }
        return Day(components: calendar.dateComponents([.era, .year, .month, .day], from: date))
    }

    var weekdayLabel: String {
        date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
    }
}
