import SwiftUI

struct FocusList: View {
    let board: FocusBoard
    let selection: FocusFilter
    @ViewState private var expandedID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let entries = board[selection]
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries.enumerated(), id: \.element.id) { index, entry in
                        let day = groupDay(entry)
                        VStack(spacing: 0) {
                            if index == 0 || day != groupDay(entries[index - 1]) {
                                dayHeader(day)
                            }
                            ReminderRow(entry: entry, expanded: expandedID == entry.id) {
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
                            }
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
        if selection == .completed {
            return entry.item.completionDate.map { board.calendar.startOfDay(for: $0) }
        }
        return entry.dueDay
    }

    private func dayHeader(_ day: Date?) -> some View {
        HStack(spacing: 6) {
            if let day {
                let offset = board.calendar.dateComponents([.day], from: board.today, to: day).day ?? 0
                if offset == 0 {
                    Text(selection == .completed ? "Completed today" : "Due today")
                        .foregroundStyle(selection == .completed ? Color.green : .accentColor)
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
                Text("Unknown completion date")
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
        switch days {
        case -1: String(localized: "Yesterday")
        case 1: String(localized: "Tomorrow")
        case ...(-2): String(localized: "\(abs(days)) days ago")
        default: String(localized: "In \(days) days")
        }
    }
}
