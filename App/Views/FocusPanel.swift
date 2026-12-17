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

    var tint: Color {
        switch self {
        case .inProgress: .blue
        case .today: .orange
        case .overdue: .red
        case .upcoming: .purple
        case .completed: .green
        case .unscheduled: .teal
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
                HStack(spacing: 3) {
                    ForEach(Array(FocusFilter.allCases.enumerated()), id: \.element) { index, filter in
                        FilterButton(filter: filter, count: board[filter].count, selected: selection == filter) {
                            selection = filter
                        }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 13)

                Divider()
                if board[selection].isEmpty {
                    message(selection.symbol, selection.empty)
                } else {
                    FocusList(board: board, selection: selection, completingIDs: store.completingIDs) {
                        store.complete($0)
                    }
                    .id(selection)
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
            // Keep secondary text readable when a bright window is behind a dark popover.
            if colorScheme == .dark { Color(nsColor: .windowBackgroundColor).opacity(0.65) }
        }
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

private struct FilterButton: View {
    let filter: FocusFilter
    let count: Int
    let selected: Bool
    let action: () -> Void
    @ViewState private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: filter.symbol)
                        .foregroundStyle(filter.tint)
                        .font(.system(size: 14, weight: .semibold))
                    Text(count, format: .number)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                Text(filter.title)
                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
            .background {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                if selected {
                    shape.fill(filter.tint.opacity(0.12))
                        .glassEffect(.regular, in: shape)
                } else if hovered {
                    shape.fill(.primary.opacity(0.055))
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(filter.title)
        .accessibilityValue(String(count))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
