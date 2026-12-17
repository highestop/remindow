import AppKit
import SwiftUI

extension FocusFilter {
    var title: String {
        switch self {
        case .inProgress: String(localized: "In Progress")
        case .today: String(localized: "Today")
        case .overdue: String(localized: "Overdue")
        case .upcoming: String(localized: "Not Started")
        case .completed: String(localized: "Completed")
        case .unscheduled: String(localized: "Unscheduled")
        }
    }

    var symbol: String {
        switch self {
        case .inProgress: "scope"
        case .today: "calendar"
        case .overdue: "exclamationmark.circle.fill"
        case .upcoming: "clock"
        case .completed: "checkmark.circle.fill"
        case .unscheduled: "tray"
        }
    }

    var empty: String {
        switch self {
        case .inProgress: String(localized: "Nothing needs attention right now")
        case .today: String(localized: "Nothing due today")
        case .overdue: String(localized: "Nothing overdue")
        case .upcoming: String(localized: "No upcoming reminders")
        case .completed: String(localized: "No completed reminders")
        case .unscheduled: String(localized: "No unscheduled reminders")
        }
    }
}

struct FocusPanel: View {
    @ObservedObject var store: ReminderStore
    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var selection = FocusFilter.inProgress
    @ViewState private var openError = false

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
            } else if openError {
                Text("Couldn’t open Reminders").foregroundStyle(.red).padding(.bottom, 10)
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
                        let symbol = Image(systemName: filter.symbol)
                        if filter == selection {
                            symbol
                        } else {
                            symbol.foregroundStyle(filter == .overdue && count > 0 ? Color.red : .accentColor)
                        }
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
                Button(action: openReminders) {
                    Label("Open Reminders", systemImage: "checklist")
                        .frame(width: 18, height: 18)
                }
                .help("Open Reminders")
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Label("Quit Apple Event Reminder", systemImage: "power")
                        .frame(width: 18, height: 18)
                }
                .help("Quit Apple Event Reminder")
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

    private func openReminders() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") else {
            openError = true
            return
        }
        NSWorkspace.shared.openApplication(at: app, configuration: .init()) { _, error in
            DispatchQueue.main.async { openError = error != nil }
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
