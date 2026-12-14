import SwiftUI

/// One reminder: completion control, click-to-edit title, notes, and the date line.
/// Idle rows render plain `Text` instead of an active multi-line `TextField`, so resizing the
/// detail column during sidebar animations never triggers TextKit relayout stalls.
struct ReminderRow: View {
    let item: ReminderItem
    let showsList: Bool
    /// In the Today list, dates show only their times.
    var omitsToday = false

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    @ViewState private var title: String
    @ViewState private var isEditingTitle = false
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
        let listColor = list?.swiftUIColor ?? Color(nsColor: RemindersPalette.blue)
        let priority = ReminderPriority(storedValue: item.priority)
        let isWritable = list?.isWritable ?? false

        HStack(alignment: .top, spacing: 10) {
            CompletionButton(isCompleted: item.isCompleted, color: listColor, isEnabled: isWritable) {
                store.setCompleted(!item.isCompleted, ids: [item.id], undoManager: model.undoManager)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if priority != .none {
                        Text(priority.marks)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(item.isCompleted ? Color.secondary : listColor)
                    }
                    titleView(isWritable: isWritable)
                }
                if let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Text(notes)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                if let url = item.url {
                    Link(url.host() ?? url.absoluteString, destination: url)
                        .font(.system(size: 12, weight: .regular))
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
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onChange(of: titleFocused) {
            if !titleFocused && isEditingTitle {
                commitTitle()
                isEditingTitle = false
            }
        }
        .onChange(of: item.title) {
            if !isEditingTitle { title = item.title }
        }
    }

    // MARK: Parts

    @ViewBuilder
    private func titleView(isWritable: Bool) -> some View {
        if isEditingTitle {
            TextField("", text: $title, axis: .vertical)
                .font(.system(size: 13, weight: .regular))
                .textFieldStyle(.plain)
                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                .focused($titleFocused)
                .onSubmit {
                    commitTitle()
                    isEditingTitle = false
                    titleFocused = false
                }
                .onExitCommand {
                    title = item.title
                    isEditingTitle = false
                    titleFocused = false
                }
        } else {
            Text(item.title)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isWritable else { return }
                    model.selectedReminderIDs = [item.id]
                    title = item.title
                    isEditingTitle = true
                    DispatchQueue.main.async { titleFocused = true }
                }
        }
    }

    @ViewBuilder
    private func detailLine(list: ReminderList?) -> some View {
        let dateText = ReminderDateText(calendar: store.calendar, omitToday: omitsToday).describe(item.schedule, now: store.now)
        let isOverdue = !item.isCompleted && store.phase(of: item) == .overdue
        let dateColor = isOverdue ? Color(nsColor: RemindersPalette.red) : Color.secondary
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
            .font(.system(size: 12, weight: .regular))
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
        isHovering || isEditingTitle || model.selectedReminderIDs.contains(item.id) || model.infoReminderID == item.id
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
            undoManager: model.undoManager,
            actionName: String(localized: "Edit Title")
        )
    }
}
