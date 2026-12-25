import Foundation

enum FocusFilter: CaseIterable {
    case today, inProgress, overdue, upcoming, unscheduled, completed, all

    // These filters partition the source. Today and All are additional views.
    static let primary = allCases.filter { $0 != .today && $0 != .all }

    /// Overdue items keep the sidebar symbol red, whether or not the filter is selected.
    func symbolAlerts(count: Int) -> Bool {
        self == .overdue && count > 0
    }
}

enum SidebarSelection: Hashable {
    case filter(FocusFilter)
    case list(String)

    var effectiveFilter: FocusFilter {
        switch self {
        case .filter(let filter): filter
        case .list: .all
        }
    }
}

struct ReminderList: Identifiable {
    let id: String
    let title: String
    let account: String
    var color: (red: Double, green: Double, blue: Double)?
}

/// Display only. Use the original calendar days for grouping and membership.
enum RelativeDayDistance: Equatable {
    case days(Int)
    case months(Int)
    case years(Double)

    init(days: Int) {
        if days.magnitude < 30 {
            self = .days(days)
            return
        }
        let months = (Double(days) / 30).rounded()
        if abs(months) < 12 {
            self = .months(Int(months))
        } else {
            // Half-year steps keep an 18-month gap distinct from one or two years.
            self = .years((Double(days) * 2 / 365.25).rounded() / 2)
        }
    }
}

struct ReminderItem: Identifiable {
    let id: String
    var title: String
    var due: DateComponents?
    var rules: [RepeatRule] = []
    var isCompleted = false
    var completionDate: Date?
    var creationDate: Date?
    var list = ""
    var account = ""
    var canComplete = true
    var color: (red: Double, green: Double, blue: Double)?
    var priority = 0
    var notes: String?
    var url: URL?
    var location: String?
    var alarms: [String] = []
    var listID = ""

    enum Priority {
        case high, medium, low
    }

    var priorityLevel: Priority? {
        switch priority {
        case 1...4: .high
        case 5: .medium
        case 6...9: .low
        default: nil
        }
    }
}

struct FocusEntry: Identifiable {
    let item: ReminderItem
    let due: Date?
    let dueDay: Date?
    let startDay: Date?
    var id: String { item.id }
    var timed: Bool { due != nil && item.due?.hour != nil }

    init(item: ReminderItem, calendar: Calendar) {
        self.item = item
        guard let parts = item.due, let year = parts.year, let month = parts.month, let day = parts.day else {
            due = nil
            dueDay = nil
            startDay = nil
            return
        }
        // A floating time uses the user's current zone. All-day reminders always keep the written day.
        var source = calendar
        if parts.hour != nil, let zone = parts.timeZone { source.timeZone = zone }
        let date = source.date(from: DateComponents(year: year, month: month, day: day,
                                                    hour: parts.hour, minute: parts.minute, second: parts.second))
        due = date
        dueDay = date.map { calendar.startOfDay(for: $0) }
        guard let date, let end = dueDay else {
            startDay = nil
            return
        }

        // Creation matters only for one-off items. A late import must not hide a due reminder.
        if item.rules.isEmpty {
            startDay = min(item.creationDate.map { calendar.startOfDay(for: $0) } ?? end, end)
            return
        }

        // Match weekdays in the original zone, then resolve both deadlines to local calendar days.
        let sourceDay = source.startOfDay(for: date)
        let previous = item.rules.compactMap { $0.previousDay(before: sourceDay, calendar: source) }.max()
        guard let previous,
              let boundary = source.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                                         second: parts.second ?? 0, of: previous),
              let start = calendar.dateInterval(of: .day, for: boundary)?.end else {
            startDay = end
            return
        }
        startDay = min(start, end)
    }

    static func ordered(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.item.isCompleted {
            let a = lhs.item.completionDate ?? .distantPast
            let b = rhs.item.completionDate ?? .distantPast
            if a != b { return a > b }
        } else if lhs.dueDay == nil && rhs.dueDay == nil {
            let a = lhs.item.creationDate ?? .distantPast
            let b = rhs.item.creationDate ?? .distantPast
            if a != b { return a > b }
        } else {
            if lhs.dueDay != rhs.dueDay { return (lhs.dueDay ?? .distantFuture) < (rhs.dueDay ?? .distantFuture) }
            if lhs.timed != rhs.timed { return lhs.timed }
            if lhs.due != rhs.due { return (lhs.due ?? .distantFuture) < (rhs.due ?? .distantFuture) }
        }
        let comparison = lhs.item.title.localizedStandardCompare(rhs.item.title)
        return comparison == .orderedSame ? lhs.id < rhs.id : comparison == .orderedAscending
    }
}

/// Day-based membership is calculated once per store or calendar change, never on a clock tick.
struct FocusBoard {
    private var contents: [FocusFilter: [FocusEntry]] = [:]
    private var listContents: [String: [FocusEntry]] = [:]
    private let duplicateListTitles: Set<String>
    let lists: [ReminderList]
    let today: Date
    let calendar: Calendar

    init(items: [ReminderItem], lists: [ReminderList] = [], now: Date, calendar: Calendar) {
        self.calendar = calendar
        let today = calendar.startOfDay(for: now)
        self.today = today
        let entries = items.map { FocusEntry(item: $0, calendar: calendar) }
        for entry in entries {
            let group: FocusFilter
            if entry.item.isCompleted {
                group = .completed
            } else if let end = entry.dueDay, let start = entry.startDay {
                group = end < today ? .overdue : (today < start ? .upcoming : .inProgress)
            } else {
                group = .unscheduled
            }
            contents[group, default: []].append(entry)
        }
        for group in FocusFilter.primary {
            contents[group]?.sort(by: FocusEntry.ordered)
        }
        contents[.today] = (contents[.inProgress] ?? []).filter { $0.dueDay == today }

        // All Lists and per-list views include incomplete reminders only.
        // Stable sorting preserves source order for equal or missing creation times.
        var incomplete = entries.filter { !$0.item.isCompleted }
        incomplete.sort { lhs, rhs in
            guard let a = lhs.item.creationDate else { return false }
            guard let b = rhs.item.creationDate else { return true }
            return a > b
        }
        contents[.all] = incomplete

        var orderedLists: [ReminderList] = []
        var seenListIDs: Set<String> = []
        for list in lists where seenListIDs.insert(list.id).inserted {
            orderedLists.append(list)
        }
        for item in items {
            guard let listID = Self.resolvedListID(for: item) else { continue }
            if seenListIDs.insert(listID).inserted {
                orderedLists.append(ReminderList(id: listID, title: item.list, account: item.account, color: item.color))
            }
        }
        self.lists = orderedLists

        var titleCounts: [String: Int] = [:]
        for list in orderedLists where !list.title.isEmpty {
            titleCounts[list.title, default: 0] += 1
        }
        duplicateListTitles = Set(titleCounts.compactMap { $0.value > 1 ? $0.key : nil })

        // Partition All Lists in order so each list view matches its incomplete-only ordering and tie-breaking.
        for entry in incomplete {
            if let listID = Self.resolvedListID(for: entry.item) {
                listContents[listID, default: []].append(entry)
            }
        }
    }

    subscript(filter: FocusFilter) -> [FocusEntry] { contents[filter] ?? [] }

    subscript(selection: SidebarSelection) -> [FocusEntry] {
        switch selection {
        case .filter(let filter): contents[filter] ?? []
        case .list(let id): listContents[id] ?? []
        }
    }

    func entries(inList id: String) -> [FocusEntry] { listContents[id] ?? [] }

    func displayTitle(for list: ReminderList) -> String {
        if duplicateListTitles.contains(list.title), !list.account.isEmpty {
            return "\(list.title) · \(list.account)"
        }
        return list.title
    }

    func resolvedSelection(for selection: SidebarSelection) -> SidebarSelection {
        if case .list(let id) = selection, !lists.contains(where: { $0.id == id }) {
            return .filter(.all)
        }
        return selection
    }

    private static func resolvedListID(for item: ReminderItem) -> String? {
        if !item.listID.isEmpty { return item.listID }
        if !item.list.isEmpty { return "\(item.account)\u{0}\(item.list)" }
        return nil
    }
}
