import SwiftUI

private extension Day {
    var monthKey: String { "\(year)-\(month)-\(day)" }
    var firstOfMonth: Day { Day(components: DateComponents(year: year, month: month, day: 1))! }
}

private struct MonthEntry {
    let item: ReminderItem
    let start: Day
    let end: Day

    init?(_ item: ReminderItem) {
        guard let due = item.due else { return nil }
        self.item = item
        // A reversed imported range remains reachable on its deadline.
        start = min(item.start ?? due, due)
        end = due
    }

    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        let leftRange = lhs.start < lhs.end
        let rightRange = rhs.start < rhs.end
        if leftRange != rightRange { return leftRange }
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end > rhs.end }
        if lhs.item.isCompleted != rhs.item.isCompleted { return !lhs.item.isCompleted }
        if lhs.item.title != rhs.item.title { return lhs.item.title < rhs.item.title }
        return lhs.item.id < rhs.item.id
    }
}

private struct MonthWeek: Identifiable {
    struct Segment: Identifiable {
        let entry: MonthEntry
        let first: Int
        let last: Int
        let lane: Int
        let continuesBefore: Bool
        let continuesAfter: Bool

        var id: String { entry.item.id }
    }

    static let visibleLanes = 2
    let id: Day
    let days: [Day?]
    let segments: [Segment]
    let dayItems: [[ReminderItem]]
    let hiddenCounts: [Int]

    init(days: [Day?], entries: [MonthEntry]) {
        self.days = days
        let weekStart = days.compactMap { $0 }.first!
        id = weekStart
        let weekEnd = days.compactMap { $0 }.last!
        var occupied = Array(repeating: 0, count: Self.visibleLanes)
        var segments: [Segment] = []
        var dayItems = Array(repeating: [ReminderItem](), count: 7)
        var hiddenCounts = Array(repeating: 0, count: 7)
        for entry in entries where entry.end >= weekStart && entry.start <= weekEnd {
            guard let first = days.firstIndex(of: max(weekStart, entry.start)),
                  let last = days.firstIndex(of: min(weekEnd, entry.end)) else { continue }
            // Seven bits describe one horizontal lane. Disjoint segments share it.
            let mask = ((1 << (last - first + 1)) - 1) << first
            let lane = occupied.firstIndex { $0 & mask == 0 }
            if let lane {
                occupied[lane] |= mask
                segments.append(Segment(entry: entry, first: first, last: last, lane: lane,
                                        continuesBefore: entry.start < weekStart, continuesAfter: entry.end > weekEnd))
            }
            for column in first...last {
                dayItems[column].append(entry.item)
                if lane == nil { hiddenCounts[column] += 1 }
            }
        }
        self.segments = segments
        self.dayItems = dayItems
        self.hiddenCounts = hiddenCounts
    }

    static func month(_ first: Day, firstWeekday: Int, items: [ReminderItem]) -> [Self] {
        let calendar = Calendar(identifier: .gregorian)
        let offset = (calendar.component(.weekday, from: first.date) - firstWeekday + 7) % 7
        let days = (calendar.range(of: .day, in: .month, for: first.date) ?? 1..<1).compactMap {
            Day(components: DateComponents(year: first.year, month: first.month, day: $0))
        }
        guard let last = days.last else { return [] }
        let entries = items.compactMap(MonthEntry.init)
            .filter { $0.start <= last && $0.end >= first }.sorted(by: MonthEntry.precedes)
        var slots = Array<Day?>(repeating: nil, count: offset) + days.map(Optional.some)
        slots += Array(repeating: nil, count: (7 - slots.count % 7) % 7)
        return stride(from: 0, to: slots.count, by: 7).map { index in
            Self(days: Array(slots[index..<(index + 7)]), entries: entries)
        }
    }
}

struct ManagementMonthCalendar: View {
    let items: [ReminderItem]
    let lists: [ReminderList]
    let today: Day
    let canCreate: Bool
    @Binding var browsedMonth: Day?
    let edit: (ReminderItem) -> Void
    let create: (Day) -> Void

    @Environment(\.calendar) private var systemCalendar
    @UIState private var showingDay: Day?
    @UIState private var showingUnscheduled = false

    private var month: Day { (browsedMonth ?? today).firstOfMonth }
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private let rule = Color(nsColor: .separatorColor).opacity(0.55)

    var body: some View {
        let weeks = MonthWeek.month(month, firstWeekday: systemCalendar.firstWeekday, items: items)
        let unscheduled = items.filter { $0.due == nil }
        let listByID = Dictionary(lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(verbatim: "\(month.year) 年 \(month.month) 月")
                    .font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("mgcalendar.month")
                monthButton(-1)
                Button("今天") { browsedMonth = nil }
                    .controlSize(.small).help("回到本月")
                    .accessibilityIdentifier("mgcalendar.today")
                monthButton(1)
                Spacer()
                if !unscheduled.isEmpty {
                    Button {
                        showingUnscheduled = true
                    } label: {
                        Label("未排期 \(unscheduled.count)", systemImage: "tray")
                            .font(.callout)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("mgcalendar.unscheduled")
                    .popover(isPresented: $showingUnscheduled) {
                        agendaPopover(day: nil, entries: unscheduled, listByID: listByID)
                    }
                }
            }
            .padding(.bottom, 12)

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(verbatim: weekdays[(systemCalendar.firstWeekday - 1 + column) % 7])
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .accessibilityHidden(true)
                }
            }
            GeometryReader { geometry in
                let height = max(87, (geometry.size.height - 1) / CGFloat(max(1, weeks.count)))
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(weeks) { week in
                            weekRow(week, listByID: listByID).frame(height: height)
                        }
                    }
                    .overlay { Rectangle().strokeBorder(rule, lineWidth: 1).allowsHitTesting(false) }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func monthButton(_ direction: Int) -> some View {
        let first = month
        let atBoundary = direction < 0 ? first.year == 1 && first.month == 1 :
            first.year == 9999 && first.month == 12
        let label = direction < 0 ? "上个月" : "下个月"
        return Button {
            if let moved = Calendar(identifier: .gregorian).date(byAdding: .month, value: direction, to: first.date) {
                browsedMonth = Day(moved)
            }
        } label: {
            Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
                .font(.caption.weight(.semibold))
                .frame(width: 19, height: 21).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(atBoundary).help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(direction < 0 ? "mgcalendar.previous" : "mgcalendar.next")
    }

    private func weekRow(_ week: MonthWeek, listByID: [String: ReminderList]) -> some View {
        GeometryReader { geometry in
            let columnWidth = geometry.size.width / 7
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        Group {
                            if let day = week.days[column] {
                                dayCell(day, entries: week.dayItems[column], hidden: week.hiddenCounts[column],
                                        listByID: listByID)
                            } else {
                                Color.secondary.opacity(0.035).accessibilityHidden(true)
                            }
                        }
                        .frame(width: columnWidth)
                        .overlay(alignment: .trailing) {
                            Rectangle().fill(rule).frame(width: 0.5).allowsHitTesting(false)
                        }
                    }
                }
                ForEach(week.segments) { segment in
                    eventBar(segment, week: week.id, list: listByID[segment.entry.item.calendarID])
                        .frame(width: max(1, CGFloat(segment.last - segment.first + 1) * columnWidth - 6),
                               height: 19)
                        .offset(x: CGFloat(segment.first) * columnWidth + 3,
                                y: CGFloat(25 + segment.lane * 21))
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(rule).frame(height: 0.5).allowsHitTesting(false)
            }
        }
    }

    private func dayCell(_ day: Day, entries: [ReminderItem], hidden: Int,
                         listByID: [String: ReminderList]) -> some View {
        let isToday = day == today
        let showing = Binding(get: { showingDay == day }, set: { value in
            if value { showingDay = day } else if showingDay == day { showingDay = nil }
        })
        return Button { showingDay = day } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: String(day.day))
                    .font(.system(size: 11, weight: isToday ? .bold : .medium)).monospacedDigit()
                    .foregroundStyle(isToday ? .white : Color.primary)
                    .frame(minWidth: 19, minHeight: 19)
                    .background { if isToday { Circle().fill(Color.indigo) } }
                    .padding(.top, 3).padding(.leading, 3)
                Spacer(minLength: 0)
                if hidden > 0 {
                    Text(verbatim: "+\(hidden) 项")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .lineLimit(1).padding(.leading, 6).padding(.bottom, 3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(isToday ? agendaTint.opacity(0.055) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(isToday ? "今天，" : "")\(day.display)，\(entries.count) 项")
        .help("查看 \(day.display) 的全部 \(entries.count) 项")
        .accessibilityIdentifier("mgcalendar.day.\(day.monthKey)")
        .popover(isPresented: showing) {
            agendaPopover(day: day, entries: entries, listByID: listByID)
        }
    }

    private func eventBar(_ segment: MonthWeek.Segment, week: Day, list: ReminderList?) -> some View {
        let item = segment.entry.item
        let color = list.map { reminderColor($0.colorHex) } ?? agendaTint
        return Button { edit(item) } label: {
            HStack(spacing: 3) {
                Capsule().fill(color).frame(width: 3)
                if segment.continuesBefore {
                    Image(systemName: "chevron.left").font(.system(size: 7, weight: .bold))
                }
                if item.isCompleted {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                }
                Text(verbatim: item.title).strikethrough(item.isCompleted)
                    .font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
                if segment.continuesAfter {
                    Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold))
                }
            }
            .padding(.vertical, 2).padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(item.isCompleted ? Color.secondary : .primary)
            .background(color.opacity(item.isCompleted ? 0.075 : 0.16), in: RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(itemDetails(item, list: list))
        .accessibilityLabel(itemDetails(item, list: list))
        .accessibilityIdentifier("mgcalendar.event.\(item.id).\(week.monthKey)")
    }

    private func agendaPopover(day: Day?, entries: [ReminderItem],
                               listByID: [String: ReminderList]) -> some View {
        let title = day.map { "\($0.month) 月 \($0.day) 日 · \($0.weekdayLabel)" } ?? "未排期"
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: title).font(.headline)
                Spacer()
                if let day {
                    Button {
                        showingDay = nil
                        create(day)
                    } label: {
                        Label("新增事项", systemImage: "plus")
                    }
                    .controlSize(.small).disabled(!canCreate)
                    .accessibilityIdentifier("mgcalendar.create")
                }
            }
            if entries.isEmpty {
                Text("当天没有事项").foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(entries) { item in
                            let list = listByID[item.calendarID]
                            Button {
                                showingDay = nil
                                showingUnscheduled = false
                                edit(item)
                            } label: {
                                HStack(spacing: 8) {
                                    Circle().fill(list.map { reminderColor($0.colorHex) } ?? agendaTint)
                                        .frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: item.title).strikethrough(item.isCompleted).lineLimit(1)
                                        Text(verbatim: itemMetadata(item, list: list))
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    if item.isCompleted { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                                }
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, minHeight: 39, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(itemDetails(item, list: list))
                            .accessibilityIdentifier("mgcalendar.\(day == nil ? "unscheduledItem" : "dayItem").\(item.id)")
                        }
                    }
                }
                .frame(height: min(CGFloat(entries.count) * 39, 235))
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(14).frame(width: 310)
    }

    private func itemMetadata(_ item: ReminderItem, list: ReminderList?) -> String {
        var details = [list?.displayTitle].compactMap { $0 }
        if let start = item.start, let due = item.due, start != due {
            details.append("\(start.month)/\(start.day) – \(due.month)/\(due.day)")
            if start > due { details.append("日期需检查") }
        }
        if let time = item.displayedDueTime { details.append("\(time) 截止") }
        if item.isCompleted { details.append("已完成") }
        return details.joined(separator: " · ")
    }

    private func itemDetails(_ item: ReminderItem, list: ReminderList?) -> String {
        [item.title, itemMetadata(item, list: list)].filter { !$0.isEmpty }.joined(separator: "，")
    }
}
