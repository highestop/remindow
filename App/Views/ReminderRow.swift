import AppKit
import SwiftUI

/// One reminder row matching system Reminders:
/// - SF Pro Rounded typography (`13 pt` title, `12 pt` notes & metadata)
/// - Subtle neutral selection highlight (`RemindersUICore` `focusedRowSelectionColor`)
/// - Hairline inset bottom divider
/// - Lightweight `Text` when idle (zero TextKit relayout during sidebar resize animations),
///   swapping to inline Title + Notes `TextField`s only while this row is actively edited.
struct ReminderRow: View {
    let item: ReminderItem
    let showsList: Bool
    /// In the Today list, dates show only their times.
    var omitsToday = false

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel

    @ViewState private var title: String
    @ViewState private var notes: String
    @ViewState private var isHovering = false
    @FocusState private var focusedField: InlineEditField?

    init(item: ReminderItem, showsList: Bool, omitsToday: Bool = false) {
        self.item = item
        self.showsList = showsList
        self.omitsToday = omitsToday
        _title = ViewState(initialValue: item.title)
        _notes = ViewState(initialValue: item.notes ?? "")
    }

    private var isSelected: Bool {
        model.selectedReminderIDs.contains(item.id)
    }

    private var isEditing: Bool {
        model.editingReminderID == item.id
    }

    var body: some View {
        let list = store.list(item.listID)
        let listColor = list?.swiftUIColor ?? Color(nsColor: RemindersPalette.blue)
        let priority = ReminderPriority(storedValue: item.priority)
        let isWritable = list?.isWritable ?? false

        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: ReminderListView.rowSpacing) {
                CompletionButton(isCompleted: item.isCompleted, color: listColor, isEnabled: isWritable) {
                    store.setCompleted(!item.isCompleted, ids: [item.id], undoManager: model.undoManager)
                }
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if priority != .none {
                            Text(priority.marks)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(item.isCompleted ? Color.secondary : listColor)
                        }
                        titleView(isWritable: isWritable)
                    }

                    notesView(isWritable: isWritable)

                    if let url = item.url {
                        Link(url.host() ?? url.absoluteString, destination: url)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .lineLimit(1)
                    }

                    detailLine(list: list)
                }

                Spacer(minLength: 4)

                // The popover hangs off the ⓘ button, as in the system app.
                infoButton(color: listColor)
                    .opacity(showsInfoButton ? 1 : 0)
                    .popover(isPresented: infoBinding, arrowEdge: .trailing) {
                        ReminderInfoView(item: item)
                            .environmentObject(store)
                            .environmentObject(model)
                    }
            }
            .padding(.horizontal, ReminderListView.rowInset)
            .padding(.vertical, 8)
            .background(rowBackground)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                guard !isEditing else { return }
                model.selectRow(item.id, command: false, shift: false)
                model.infoReminderID = item.id
            }
            .onTapGesture {
                handleRowTap()
            }

            ReminderListView.rowDivider
                .opacity(isSelected || isEditing ? 0 : 1)
        }
        .onHover { isHovering = $0 }
        .onChange(of: isEditing) {
            if isEditing {
                title = item.title
                notes = item.notes ?? ""
                let target = model.editingField
                DispatchQueue.main.async { focusedField = target }
            } else {
                commitInlineEdits()
                focusedField = nil
            }
        }
        .onChange(of: model.editingField) {
            if isEditing {
                let target = model.editingField
                DispatchQueue.main.async { focusedField = target }
            }
        }
        .onChange(of: focusedField) {
            if focusedField == nil && isEditing {
                DispatchQueue.main.async {
                    if focusedField == nil && isEditing {
                        commitInlineEdits()
                        model.endEditing()
                    }
                }
            }
        }
        .onChange(of: item.title) {
            if !isEditing { title = item.title }
        }
        .onChange(of: item.notes) {
            if !isEditing { notes = item.notes ?? "" }
        }
    }

    // MARK: Parts

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected || isEditing {
            let fill = model.isWindowKey ? RemindersPalette.focusedRowSelection : RemindersPalette.unfocusedRowSelection
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: fill))
                .padding(.horizontal, 8)
        }
    }

    @ViewBuilder
    private func titleView(isWritable: Bool) -> some View {
        if isEditing && isWritable {
            TextField("", text: $title, axis: .vertical)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .textFieldStyle(.plain)
                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                .focused($focusedField, equals: .title)
                .onSubmit {
                    commitInlineEdits()
                    focusedField = nil
                    model.endEditing()
                }
                .onExitCommand {
                    cancelInlineEdits()
                }
        } else {
            Text(item.title)
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    handleTextTap(field: .title, isWritable: isWritable)
                }
        }
    }

    @ViewBuilder
    private func notesView(isWritable: Bool) -> some View {
        if isEditing && isWritable {
            TextField("", text: $notes, prompt: Text("Notes"), axis: .vertical)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .textFieldStyle(.plain)
                .focused($focusedField, equals: .notes)
                .onExitCommand {
                    cancelInlineEdits()
                }
        } else if let trimmed = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            Text(trimmed)
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    handleTextTap(field: .notes, isWritable: isWritable)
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
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .lineLimit(1)
        }
    }

    private func infoButton(color: Color) -> some View {
        Button {
            model.endEditing()
            model.selectRow(item.id, command: false, shift: false)
            model.infoReminderID = item.id
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 17))
                .foregroundStyle(color)
                .frame(width: 17, height: 17)
                .padding(.top, 1)
        }
        .buttonStyle(.plain)
        .help("Show Info")
        .accessibilityLabel("Show Info")
    }

    private var showsInfoButton: Bool {
        isHovering || isEditing || isSelected || model.infoReminderID == item.id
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

    // MARK: Interaction & Editing

    private func handleRowTap() {
        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let command = flags.contains(.command)
        let shift = flags.contains(.shift)
        model.window?.makeFirstResponder(nil)
        model.selectRow(item.id, command: command, shift: shift)
    }

    private func handleTextTap(field: InlineEditField, isWritable: Bool) {
        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let command = flags.contains(.command)
        let shift = flags.contains(.shift)
        if command || shift || !isWritable {
            model.window?.makeFirstResponder(nil)
            model.selectRow(item.id, command: command, shift: shift)
            return
        }
        model.beginEditing(item.id, field: field)
    }

    /// Saves changed title and/or notes in a single EventKit write. An emptied title reverts cleanly.
    private func commitInlineEdits() {
        var changes = ReminderChanges()
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty {
            title = item.title
        } else if trimmedTitle != item.title {
            title = trimmedTitle
            changes.title = trimmedTitle
        }

        let normalizedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes
        if normalizedNotes != item.notes {
            changes.notes = .some(normalizedNotes)
        }

        guard !changes.isEmpty else { return }
        let actionName: String
        if changes.title != nil && changes.notes == nil {
            actionName = String(localized: "Edit Title")
        } else if changes.title == nil && changes.notes != nil {
            actionName = String(localized: "Edit Notes")
        } else {
            actionName = String(localized: "Edit Reminder")
        }
        store.apply(changes, to: item.id, undoManager: model.undoManager, actionName: actionName)
    }

    private func cancelInlineEdits() {
        title = item.title
        notes = item.notes ?? ""
        focusedField = nil
        model.endEditing()
    }
}
