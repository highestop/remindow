import AppKit
import SwiftUI

extension FocusFilter {
    var title: String {
        switch self {
        case .inProgress: String(localized: "In Progress")
        case .today: String(localized: "Today")
        case .overdue: String(localized: "Overdue")
        case .upcoming: String(localized: "Not Started")
        case .unscheduled: String(localized: "Unscheduled")
        case .completed: String(localized: "Completed")
        case .all: String(localized: "All")
        }
    }

    var symbol: String {
        switch self {
        case .inProgress: "scope"
        case .today: "calendar"
        case .overdue: "exclamationmark.circle.fill"
        case .upcoming: "clock"
        case .unscheduled: "tray"
        case .completed: "checkmark.circle.fill"
        case .all: "tray.full"
        }
    }

    var empty: String {
        switch self {
        case .inProgress: String(localized: "Nothing needs attention right now")
        case .today: String(localized: "Nothing due today")
        case .overdue: String(localized: "Nothing overdue")
        case .upcoming: String(localized: "No upcoming reminders")
        case .unscheduled: String(localized: "No unscheduled reminders")
        case .completed: String(localized: "No completed reminders")
        case .all: String(localized: "No reminders")
        }
    }
}

struct FocusPanel: View {
    @ObservedObject var store: ReminderStore
    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var selection = FocusFilter.inProgress
    @ViewState private var openError: LocalizedStringKey?

    var body: some View {
        VStack(spacing: 0) {
            header
            switch store.phase {
            case .ready(let board):
                Divider()
                HStack(spacing: 0) {
                    sidebar(board)
                    Divider()
                    if board[selection].isEmpty {
                        message(selection.symbol, selection.empty)
                    } else {
                        FocusList(board: board, selection: selection, completingIDs: store.completingIDs) {
                            store.complete($0)
                        }
                        .id(selection)
                    }
                }
            case .loading:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .needsAccess:
                accessView(denied: false)
            case .denied:
                accessView(denied: true)
            case .failed:
                VStack(spacing: 14) {
                    messageContent("exclamationmark.triangle", String(localized: "Couldn’t load reminders"))
                    Button("Try Again") { store.reload() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let completionError = store.completionError {
                Text(completionError).foregroundStyle(.red).padding(.bottom, 10)
            } else if let openError {
                Text(openError).foregroundStyle(.red).padding(.bottom, 10)
            }
        }
        .fontDesign(.rounded)
        .background {
            // Keep secondary text readable over contrasting windows.
            Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.65 : 0.8)
        }
    }

    private func sidebar(_ board: FocusBoard) -> some View {
        List(selection: $selection) {
            ForEach(FocusFilter.allCases.enumerated(), id: \.element) { index, filter in
                let count = board[filter].count
                Button {
                    selection = filter
                } label: {
                    Label {
                        Text(filter.title).lineLimit(1)
                    } icon: {
                        SidebarSymbol(filter: filter, count: count)
                    }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                .badge(Text(count, format: .number))
                .tag(filter)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .contentMargins(.vertical, 8, for: .scrollContent)
        .frame(width: 184)
    }

    private var header: some View {
        let date = store.displayDate
        return HStack(spacing: 8) {
            Text(date, format: .dateTime.month(.wide).day())
                .font(.title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(date, format: .dateTime.weekday(.wide))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Group {
                headerButton("Open Calendar", systemImage: "calendar") {
                    openApplication("com.apple.iCal", failure: "Couldn’t open Calendar")
                }
                headerButton("Open Reminders", systemImage: "checklist") {
                    openApplication("com.apple.reminders", failure: "Couldn’t open Reminders")
                }
                headerButton("Quit Remindow", systemImage: "power") {
                    NSApp.terminate(nil)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 16)
        .padding(.bottom, 13)
    }

    private func headerButton(_ title: LocalizedStringKey, systemImage: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(width: 18, height: 18)
        }
        .help(title)
    }

    private func openApplication(_ bundleID: String, failure: LocalizedStringKey) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            openError = failure
            return
        }
        NSWorkspace.shared.openApplication(at: app, configuration: .init()) { _, error in
            DispatchQueue.main.async { openError = error == nil ? nil : failure }
        }
    }

    private func messageContent(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
        }
    }

    private func message(_ icon: String, _ title: String) -> some View {
        messageContent(icon, title).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func accessView(denied: Bool) -> some View {
        VStack(spacing: 12) {
            messageContent("checklist", String(localized: "See what needs attention"))
            Text("Allow Reminders access to see due dates, repeat schedules and mark reminders complete.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if denied {
                Text("System Settings → Privacy & Security → Reminders")
                    .font(.callout).multilineTextAlignment(.center)
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                Button("Allow Access") { store.requestAccess() }
            }
        }
        .padding(40)
        .buttonStyle(.glassProminent)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SidebarSymbol: View {
    let filter: FocusFilter
    let count: Int
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let symbol = Image(systemName: filter.symbol)
        if prominence == .increased {
            // The emphasized accent highlight needs the system foreground to stay legible.
            symbol
        } else {
            symbol.foregroundStyle(filter.symbolAlerts(count: count) ? Color.red : .accentColor)
        }
    }
}
