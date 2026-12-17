import SwiftUI

struct FocusList: View {
    let board: FocusBoard
    let selection: FocusFilter
    let completingIDs: Set<String>
    let complete: (ReminderItem) -> Void
    @ViewState private var expandedID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let entries = board[selection]
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries.enumerated(), id: \.element.id) { index, entry in
                        let day = groupDay(entry)
                        let canComplete = !entry.item.isCompleted && entry.item.canComplete
                        VStack(spacing: 0) {
                            if index == 0 || day != groupDay(entries[index - 1]) {
                                dayHeader(day)
                            }
                            ReminderRow(
                                entry: entry,
                                filter: selection,
                                expanded: expandedID == entry.id,
                                isCompleting: completingIDs.contains(entry.id),
                                toggle: {
                                    let opening = expandedID != entry.id
                                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                                        expandedID = opening ? entry.id : nil
                                    } completion: {
                                        // Wait for the expanded height to extend the scroll range at the end of the list.
                                        guard opening, expandedID == entry.id else { return }
                                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                                            proxy.scrollTo(entry.id, anchor: .top)
                                        }
                                    }
                                },
                                complete: canComplete ? {
                                    if expandedID == entry.id {
                                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                                            expandedID = nil
                                        }
                                    }
                                    complete(entry.item)
                                } : nil
                            )
                        }
                        .id(entry.id)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.bottom, 12)
            }
        }
    }

    private func groupDay(_ entry: FocusEntry) -> Date? {
        switch selection {
        case .all: entry.item.creationDate.map { board.calendar.startOfDay(for: $0) }
        case .completed: entry.item.completionDate.map { board.calendar.startOfDay(for: $0) }
        default: entry.dueDay
        }
    }

    private func dayHeader(_ day: Date?) -> some View {
        HStack(spacing: 6) {
            if let day {
                let offset = board.calendar.dateComponents([.day], from: board.today, to: day).day ?? 0
                if offset == 0 {
                    switch selection {
                    case .all: Text("Created today").foregroundStyle(Color.accentColor)
                    case .completed: Text("Completed today").foregroundStyle(Color.green)
                    default: Text("Due today").foregroundStyle(Color.accentColor)
                    }
                } else {
                    let sameYear = board.calendar.isDate(day, equalTo: board.today, toGranularity: .year)
                    let style = Date.FormatStyle.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                    Text(distance(offset))
                        .foregroundStyle(selection == .overdue ? Color.red : .primary)
                    Spacer()
                    Text(day, format: sameYear ? style : style.year())
                        .foregroundStyle(.secondary)
                }
            } else {
                switch selection {
                case .all: Text("Unknown creation date")
                case .completed: Text("Unknown completion date")
                default: Text("No due date")
                }
            }
        }
        .font(.system(.subheadline, design: .rounded).weight(.bold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 2)
        .accessibilityAddTraits(.isHeader)
    }

    private func distance(_ days: Int) -> String {
        let span: String
        switch RelativeDayDistance(days: days) {
        case .days(-1): return String(localized: "Yesterday")
        case .days(1): return String(localized: "Tomorrow")
        case .days(let count):
            return count < 0 ? String(localized: "\(abs(count)) days ago") : String(localized: "In \(count) days")
        case .months(let count):
            span = abs(count) == 1 ? String(localized: "1 month") : String(localized: "\(abs(count)) months")
        case .years(let count):
            span = abs(count) == 1 ? String(localized: "1 year") : String(localized: "\(abs(count).formatted()) years")
        }
        return days < 0 ? String(localized: "About \(span) ago") : String(localized: "In about \(span)")
    }
}
