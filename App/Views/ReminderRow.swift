import SwiftUI

/// One reminder: completion control, editable title, notes, and the date line.
struct ReminderRow: View {
    let item: ReminderItem
    let showsList: Bool
    /// In the Today list, dates show only their times.
    var omitsToday = false

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @Environment(\.undoManager) private var undoManager

    @ViewState private var title: String
    @ViewState private var isHovering = false
    @FocusState private var titleFocused: Bool

    init(item: ReminderItem, showsList: Bool, omitsToday: Bool = false) {
        self.item = item
        self.showsList = showsList
        self.omitsToday = omitsToday
        _title = ViewState(initialValue: item.title)
    }

    var body: some View {
        let list = store.list(item.listID)
        let listColor = list?.swiftUIColor ?? .accentColor
        let priority = ReminderPriority(storedValue: item.priority)
        let isWritable = list?.isWritable ?? false

        HStack(alignment: .top, spacing: 10) {
            CompletionButton(isCompleted: item.isCompleted, color: listColor, isEnabled: isWritable) {
                store.setCompleted(!item.isCompleted, ids: [item.id], undoManager: undoManager)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if priority != .none {
                        Text(priority.marks)
                            .fontWeight(.semibold)
                            .foregroundStyle(item.isCompleted ? Color.secondary : listColor)
                    }
                    TextField("", text: $title, axis: .vertical)
                        .textFieldStyle(.plain)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                        .focused($titleFocused)
                        .disabled(!isWritable)
                        .onSubmit { commitTitle() }
                        .onExitCommand {
                            title = item.title
                            titleFocused = false
                        }
                }
                if let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Text(notes)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                if let url = item.url {
                    Link(url.host() ?? url.absoluteString, destination: url)
                        .font(.callout)
                        .lineLimit(1)
                }
                detailLine(list: list)
            }

            Spacer(minLength: 4)

            // The popover hangs off the ⓘ button, as in the system app.
            infoButton
                .opacity(showsInfoButton ? 1 : 0)
                .popover(isPresented: infoBinding, arrowEdge: .trailing) {
                    ReminderInfoView(item: item)
                        .environmentObject(store)
                        .environmentObject(model)
                }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onChange(of: titleFocused) {
            if !titleFocused { commitTitle() }
        }
        .onChange(of: item.title) {
            if !titleFocused { title = item.title }
        }
    }

    // MARK: Parts

    @ViewBuilder
    private func detailLine(list: ReminderList?) -> some View {
        let dateText = ReminderDateText(calendar: store.calendar, omitToday: omitsToday).describe(item.schedule, now: store.now)
        let isOverdue = !item.isCompleted && store.phase(of: item) == .overdue
        let dateColor = isOverdue ? Color.red : Color.secondary
        // Same order as the system app: list name, date, then repeat.
        if dateText != nil || item.isRecurring || (showsList && list != nil) {
            HStack(spacing: 6) {
                if showsList, let list {
                    Text(list.title)
                        .foregroundStyle(.secondary)
                }
                if let dateText {
                    Text(dateText)
                        .foregroundStyle(dateColor)
                }
                if item.isRecurring {
                    HStack(spacing: 3) {
                        Image(systemName: "repeat")
                            .imageScale(.small)
                        if let label = item.repeatLabel {
                            Text(label)
                        }
                    }
                    .foregroundStyle(dateColor)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(item.repeatLabel ?? String(localized: "Repeats"))
                }
            }
            .font(.callout)
            .lineLimit(1)
        }
    }

    private var infoButton: some View {
        Button {
            model.infoReminderID = item.id
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 15))
                .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
        .help("Show Info")
        .accessibilityLabel("Show Info")
    }

    private var showsInfoButton: Bool {
        isHovering || titleFocused || model.selectedReminderIDs.contains(item.id) || model.infoReminderID == item.id
    }

    private var infoBinding: Binding<Bool> {
        Binding(
            get: { model.infoReminderID == item.id },
            set: { isPresented in
                if !isPresented && model.infoReminderID == item.id {
                    model.infoReminderID = nil
                }
            }
        )
    }

    // MARK: Editing

    /// An emptied title reverts instead of saving a blank reminder.
    private func commitTitle() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            title = item.title
            return
        }
        guard trimmed != item.title else { return }
        title = trimmed
        store.apply(
            ReminderChanges(title: trimmed),
            to: item.id,
            undoManager: undoManager,
            actionName: String(localized: "Edit Title")
        )
    }
}
