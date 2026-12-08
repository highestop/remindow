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

    let id: Day
    let days: [Day?]
    let segments: [Segment]
    let dayItems: [[ReminderItem]]
    let hiddenCounts: [Int]

    init(days: [Day?], entries: [MonthEntry], lanes: Int) {
        self.days = days
        let weekStart = days.compactMap { $0 }.first!
        id = weekStart
        let weekEnd = days.compactMap { $0 }.last!
        var occupied = Array(repeating: 0, count: lanes)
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

    static func weekCount(_ first: Day, firstWeekday: Int) -> Int {
        let calendar = Calendar(identifier: .gregorian)
        let offset = (calendar.component(.weekday, from: first.date) - firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: first.date)?.count ?? 0
        return (offset + days + 6) / 7
    }

    static func month(_ first: Day, firstWeekday: Int, items: [ReminderItem], lanes: Int) -> [Self] {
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
            Self(days: Array(slots[index..<(index + 7)]), entries: entries, lanes: lanes)
        }
    }
}

enum CalendarAgendaSelection: Hashable {
    case day(Day)
    case unscheduled

    var day: Day? {
        if case let .day(day) = self { return day }
        return nil
    }
}

struct ManagementMonthCalendar<Filters: View>: View {
    let items: [ReminderItem]
    let lists: [ReminderList]
    let today: Day
    let canCreate: Bool
    @Binding var browsedMonth: Day?
    @Binding var selection: CalendarAgendaSelection
    let isBusy: (ReminderItem) -> Bool
    let edit: (ReminderItem) -> Void
    let create: (Day?) -> Void
    let complete: (ReminderItem) -> Void
    @ViewBuilder let filters: () -> Filters

    @Environment(\.calendar) private var systemCalendar
    @UIState private var presentedAgenda: CalendarAgendaSelection?

    private var month: Day { (browsedMonth ?? today).firstOfMonth }
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private let rule = ReminderDesign.separator

    var body: some View {
        let listByID = Dictionary(lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let unscheduled = items.filter { $0.due == nil }
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820
            VStack(alignment: .leading, spacing: ReminderDesign.Space.medium) {
                header
                Divider()
                HStack(alignment: .top, spacing: ReminderDesign.Space.large) {
                    VStack(alignment: .leading, spacing: ReminderDesign.Space.small) {
                        monthControls(unscheduled: unscheduled, wide: wide, listByID: listByID)
                        monthGrid(compact: !wide, listByID: listByID)
                    }
                    if wide {
                        agendaPane(selection, entries: agendaEntries(for: selection, unscheduled: unscheduled),
                                   listByID: listByID, compact: false)
                            .frame(width: 248)
                            .reminderPanel()
                    }
                }
            }
            .onChange(of: wide) { _, _ in presentedAgenda = nil }
        }
        .onChange(of: month) { _, _ in presentedAgenda = nil }
        .onChange(of: selection) { _, next in
            if presentedAgenda != next { presentedAgenda = nil }
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center) {
                monthHeading
                Spacer(minLength: 14)
                filters().fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: ReminderDesign.Space.small) {
                monthHeading
                filters()
            }
        }
        .padding(.horizontal, 5)
    }

    private var monthHeading: some View {
        ReminderHeading(title: "\(month.year) 年 \(month.month) 月", identifier: "mgcalendar.month") {
            Text("排期月历")
        }
        .monospacedDigit()
    }

    private func monthControls(unscheduled: [ReminderItem], wide: Bool,
                               listByID: [String: ReminderList]) -> some View {
        HStack(spacing: ReminderDesign.Space.small) {
            ReminderDateNavigation(previousDisabled: month.year == 1 && month.month == 1,
                                   nextDisabled: month.year == 9999 && month.month == 12,
                                   previousID: "mgcalendar.previous", todayID: "mgcalendar.today", nextID: "mgcalendar.next",
                                   step: moveMonth) {
                browsedMonth = nil
                selection = .day(today)
                presentedAgenda = nil
            }
            Spacer(minLength: 4)
            Button {
                selection = .unscheduled
                if !wide { presentedAgenda = .unscheduled }
            } label: {
                Label("未排期 \(unscheduled.count)", systemImage: "tray")
                    .lineLimit(1)
            }
            .buttonStyle(.bordered)
            .tint(selection == .unscheduled ? ReminderDesign.accent : nil)
            .controlSize(.small)
            .accessibilityAddTraits(selection == .unscheduled ? .isSelected : [])
            .accessibilityIdentifier("mgcalendar.unscheduled")
            .popover(isPresented: popoverBinding(.unscheduled)) {
                agendaPane(.unscheduled, entries: unscheduled, listByID: listByID, compact: true)
            }
        }
    }

    private func monthGrid(compact: Bool, listByID: [String: ReminderList]) -> some View {
        let firstWeekday = systemCalendar.firstWeekday
        let weekCount = MonthWeek.weekCount(month, firstWeekday: firstWeekday)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    let weekday = (firstWeekday - 1 + column) % 7
                    Text(verbatim: weekdays[weekday])
                        .font(ReminderDesign.TypeStyle.micro).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(weekday == 0 || weekday == 6 ? Color.primary.opacity(0.035) : .clear)
                        .accessibilityHidden(true)
                }
            }
            .background(ReminderDesign.panel)
            GeometryReader { geometry in
                let height = max(80, geometry.size.height / CGFloat(max(1, weekCount)))
                let laneCount = min(4, max(2, Int((height - 43) / 20)))
                let weeks = MonthWeek.month(month, firstWeekday: firstWeekday, items: items, lanes: laneCount)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(weeks) { week in
                            weekRow(week, compact: compact, firstWeekday: firstWeekday, listByID: listByID)
                                .frame(height: height)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ReminderDesign.Radius.panel))
        .overlay {
            RoundedRectangle(cornerRadius: ReminderDesign.Radius.panel).strokeBorder(rule.opacity(0.64), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func moveMonth(_ direction: Int) {
        if let moved = Calendar(identifier: .gregorian).date(byAdding: .month, value: direction, to: month.date) {
            let nextMonth = Day(moved)
            browsedMonth = nextMonth
            if case .day = selection { selection = .day(nextMonth) }
        }
    }

    private func weekRow(_ week: MonthWeek, compact: Bool, firstWeekday: Int,
                         listByID: [String: ReminderList]) -> some View {
        GeometryReader { geometry in
            let columnWidth = geometry.size.width / 7
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let weekday = (firstWeekday - 1 + column) % 7
                        Group {
                            if let day = week.days[column] {
                                dayCell(day, entries: week.dayItems[column], hidden: week.hiddenCounts[column],
                                        compact: compact, listByID: listByID)
                            } else {
                                Color.primary.opacity(0.04).accessibilityHidden(true)
                            }
                        }
                        .frame(width: columnWidth)
                        .background(weekday == 0 || weekday == 6 ? Color.primary.opacity(0.023) : .clear)
                        .overlay(alignment: .trailing) {
                            if column < 6 {
                                Rectangle().fill(rule).frame(width: 0.5).allowsHitTesting(false)
                            }
                        }
                    }
                }
                ForEach(week.segments) { segment in
                    eventBar(segment, week: week.id, list: listByID[segment.entry.item.calendarID])
                        .frame(width: max(1, CGFloat(segment.last - segment.first + 1) * columnWidth - 6),
                               height: 18)
                        .offset(x: CGFloat(segment.first) * columnWidth + 3,
                                y: CGFloat(27 + segment.lane * 20))
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(rule).frame(height: 0.5).allowsHitTesting(false)
            }
        }
    }

    private func dayCell(_ day: Day, entries: [ReminderItem], hidden: Int, compact: Bool,
                         listByID: [String: ReminderList]) -> some View {
        let todayCell = day == today
        let active = day == selection.day
        return Button {
            selection = .day(day)
            if compact { presentedAgenda = .day(day) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ReminderDayNumber(day: day, isToday: todayCell, isSelected: active)
                    .padding(.top, 2)
                    .padding(.leading, ReminderDesign.Space.xSmall)
                Spacer(minLength: 0)
                if hidden > 0 {
                    Text(verbatim: "+\(hidden) 项")
                        .font(ReminderDesign.TypeStyle.micro).foregroundStyle(.secondary)
                        .lineLimit(1).padding(.leading, 7).padding(.bottom, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .reminderSelection(active)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(todayCell ? "今天，" : "")\(day.display)，\(entries.count) 项")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("查看 \(day.display) 的全部 \(entries.count) 项")
        .accessibilityIdentifier("mgcalendar.day.\(day.monthKey)")
        .contextMenu {
            Button("新建事项…", systemImage: "plus") { create(day) }.disabled(!canCreate)
        }
        .popover(isPresented: popoverBinding(.day(day))) {
            agendaPane(.day(day), entries: agendaOrder(entries), listByID: listByID, compact: true)
        }
    }

    private func eventBar(_ segment: MonthWeek.Segment, week: Day, list: ReminderList?) -> some View {
        let item = segment.entry.item
        let color = list.map { reminderColor($0.colorHex) } ?? ReminderDesign.accent
        return Button { edit(item) } label: {
            HStack(spacing: 4) {
                Capsule().fill(color).frame(width: 3)
                if segment.continuesBefore {
                    Image(systemName: "chevron.left").font(.system(size: 7, weight: .bold))
                }
                if item.isCompleted {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .bold))
                }
                ReminderItemTitle(item: item, compact: true).lineLimit(1)
                Spacer(minLength: 0)
                if segment.continuesAfter {
                    Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold))
                }
            }
            .padding(.vertical, 2).padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(item.isCompleted ? Color.secondary : .primary)
            .background(color.opacity(item.isCompleted ? 0.075 : 0.16), in: RoundedRectangle(cornerRadius: ReminderDesign.Space.xSmall))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(isBusy(item))
        .help(itemDetails(item, list: list))
        .accessibilityLabel(itemDetails(item, list: list))
        .accessibilityIdentifier("mgcalendar.event.\(item.id).\(week.monthKey)")
    }

    private func popoverBinding(_ target: CalendarAgendaSelection) -> Binding<Bool> {
        Binding(get: { presentedAgenda == target }, set: { visible in
            if visible { presentedAgenda = target }
            else if presentedAgenda == target { presentedAgenda = nil }
        })
    }

    private func agendaEntries(for target: CalendarAgendaSelection, unscheduled: [ReminderItem]) -> [ReminderItem] {
        guard let day = target.day else { return unscheduled }
        return agendaOrder(items.filter {
            guard let entry = MonthEntry($0) else { return false }
            return entry.start <= day && entry.end >= day
        })
    }

    private func agendaOrder(_ items: [ReminderItem]) -> [ReminderItem] {
        let ordered = ReminderRules.byDeadline(items)
        return ordered.filter { !$0.isCompleted } + ordered.filter(\.isCompleted)
    }

    private func agendaPane(_ target: CalendarAgendaSelection, entries: [ReminderItem],
                            listByID: [String: ReminderList], compact: Bool) -> some View {
        let title = target.day.map { "\($0.month) 月 \($0.day) 日" } ?? "未排期"
        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 5) {
                ReminderHeading(title: title, level: .section, identifier: "mgcalendar.agendaTitle") {
                    Text(target.day.map { "\($0.weekdayLabel) · \(entries.count) 项" } ?? "\(entries.count) 项")
                }
                Spacer(minLength: ReminderDesign.Space.xSmall)
                ReminderIconButton(title: "在此新建事项", symbol: "plus", bordered: true) {
                    presentedAgenda = nil
                    create(target.day)
                }
                .disabled(!canCreate)
                .accessibilityIdentifier("mgcalendar.create")
            }
            Divider()
            if entries.isEmpty {
                Text(target.day == nil ? "没有未排期的事项" : "这一天没有安排")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.vertical, 3)
                if !compact { Spacer(minLength: 0) }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(entries) { item in
                            agendaRow(item, list: listByID[item.calendarID], target: target)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: compact ? min(CGFloat(entries.count) * 52, 270) : .infinity)
            }
        }
        .padding(ReminderDesign.Space.medium)
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity, alignment: .topLeading)
        .frame(width: compact ? 320 : nil)
    }

    private func agendaRow(_ item: ReminderItem, list: ReminderList?, target: CalendarAgendaSelection) -> some View {
        HStack(alignment: .top, spacing: ReminderDesign.Space.small) {
            ReminderCompletionButton(item: item, isWritable: list?.isWritable == true, isBusy: isBusy(item)) {
                complete(item)
            }
            Button {
                presentedAgenda = nil
                edit(item)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    ReminderItemTitle(item: item).lineLimit(2)
                    HStack(spacing: 5) {
                        if let list { ReminderListDot(color: reminderColor(list.colorHex)) }
                        Text(verbatim: itemMetadata(item, list: list))
                            .font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(isBusy(item))
            .help(itemDetails(item, list: list))
            .accessibilityLabel(itemDetails(item, list: list))
            .accessibilityIdentifier("mgcalendar.\(target.day == nil ? "unscheduledItem" : "dayItem").\(item.id)")
        }
        .padding(.vertical, ReminderDesign.Space.small)
        .overlay(alignment: .bottom) {
            Divider().padding(.leading, ReminderDesign.iconTarget + ReminderDesign.Space.small)
                .allowsHitTesting(false)
        }
    }

    private func itemMetadata(_ item: ReminderItem, list: ReminderList?) -> String {
        var details = [list?.title].compactMap { $0 }
        if let start = item.start, let due = item.due, start != due {
            details.append("\(start.month)/\(start.day) – \(due.month)/\(due.day)")
            if start > due { details.append("日期需检查") }
        }
        if let time = item.displayedDueTime { details.append("\(time) 截止") }
        if item.isCompleted { details.append("已完成") }
        return details.joined(separator: " · ")
    }

    private func itemDetails(_ item: ReminderItem, list: ReminderList?) -> String {
        [item.displayTitle, itemMetadata(item, list: list)].filter { !$0.isEmpty }.joined(separator: "，")
    }
}
