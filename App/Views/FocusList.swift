import SwiftUI

struct FocusList: View {
    private struct ScrollTarget: Hashable { let id: String }
    private static let inset: CGFloat = 9

    let board: FocusBoard
    let selection: SidebarSelection
    let completingIDs: Set<String>
    let complete: (ReminderItem) -> Void
    @ViewState private var expandedID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var filter: FocusFilter { selection.effectiveFilter }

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
                                filter: filter,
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
                                            proxy.scrollTo(ScrollTarget(id: entry.id))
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
                            .background {
                                if expandedID == entry.id {
                                    revealTarget(for: entry.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Self.inset)
                .padding(.bottom, 12)
            }
        }
    }

    // Include the inset in the scroll target without changing row spacing.
    private func revealTarget(for id: String) -> some View {
        GeometryReader { target in
            let viewportHeight = target.bounds(of: .scrollView)?.height ?? .infinity
            let cardHeight = target.size.height - 2 * Self.inset
            // Share scarce space evenly. For oversized cards, start at the title.
            Color.clear
                .frame(height: min(target.size.height, viewportHeight))
                .id(ScrollTarget(id: id))
                .frame(maxHeight: .infinity, alignment: cardHeight > viewportHeight ? .top : .center)
        }
        .padding(.vertical, -Self.inset)
        .allowsHitTesting(false)
    }

    private func groupDay(_ entry: FocusEntry) -> Date? {
        switch filter {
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
                    switch filter {
                    case .all: Text("Created today").foregroundStyle(Color.accentColor)
                    case .completed: Text("Completed today").foregroundStyle(Color.green)
                    default: Text("Due today").foregroundStyle(Color.accentColor)
                    }
                } else {
                    let sameYear = board.calendar.isDate(day, equalTo: board.today, toGranularity: .year)
                    let style = Date.FormatStyle.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                    Text(distance(offset))
                        .foregroundStyle(filter == .overdue ? Color.red : .primary)
                    Spacer()
                    Text(day, format: sameYear ? style : style.year())
                        .foregroundStyle(.secondary)
                }
            } else {
                switch filter {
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
        .padding(.bottom, 6)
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
