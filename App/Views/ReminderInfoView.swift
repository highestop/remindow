import SwiftUI

/// One date field in the info popover.
struct ScheduleField: Equatable {
    var isOn: Bool
    var date: Date
    var hasTime: Bool
    /// Kept from the stored value so an untouched time keeps its original zone.
    var timeZone: TimeZone?

    init(components: DateComponents?, fallback: Date, calendar: Calendar) {
        if let components, let date = ReminderRules.date(from: components, calendar: calendar) {
            isOn = true
            self.date = date
            hasTime = ReminderRules.hasTime(components)
            timeZone = components.timeZone
        } else {
            isOn = false
            date = fallback
            hasTime = false
            timeZone = nil
        }
    }

    func components(calendar: Calendar) -> DateComponents? {
        guard isOn else { return nil }
        return ReminderRules.components(
            for: date,
            includesTime: hasTime,
            timeZone: hasTime ? timeZone : nil,
            calendar: calendar
        )
    }
}

/// Editable copy of a reminder. Only fields that differ from the original are written back.
struct ReminderDraft: Equatable {
    var title: String
    var notes: String
    var urlText: String
    var start: ScheduleField
    var end: ScheduleField
    var priority: ReminderPriority
    var listID: String

    init(item: ReminderItem, now: Date, calendar: Calendar) {
        title = item.title
        notes = item.notes ?? ""
        urlText = item.url?.absoluteString ?? ""
        let today = calendar.startOfDay(for: now)
        start = ScheduleField(components: item.schedule.start, fallback: today, calendar: calendar)
        end = ScheduleField(components: item.schedule.due, fallback: today, calendar: calendar)
        priority = ReminderPriority(storedValue: item.priority)
        listID = item.listID
    }

    func changes(from item: ReminderItem, calendar: Calendar) -> ReminderChanges {
        var changes = ReminderChanges()
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty && trimmedTitle != item.title {
            changes.title = trimmedTitle
        }
        if notes != (item.notes ?? "") {
            changes.notes = .some(notes.isEmpty ? nil : notes)
        }
        let trimmedURL = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        let newURL: URL? = trimmedURL.isEmpty ? nil : URL(string: trimmedURL)
        if (trimmedURL.isEmpty || newURL != nil) && newURL != item.url {
            changes.url = .some(newURL)
        }
        let newStart = start.components(calendar: calendar)
        if !ReminderRules.sameValue(newStart, item.schedule.start) {
            changes.start = .some(newStart)
        }
        let newDue = end.components(calendar: calendar)
        if !ReminderRules.sameValue(newDue, item.schedule.due) {
            changes.due = .some(newDue)
        }
        if priority != ReminderPriority(storedValue: item.priority) {
            changes.priority = priority.rawValue
        }
        if listID != item.listID {
            changes.listID = listID
        }
        return changes
    }

    /// Keeps the start no later than the end by moving the field the user did not touch.
    mutating func keepOrder(changedStart: Bool, calendar: Calendar) {
        guard start.isOn, end.isOn,
              let startComponents = start.components(calendar: calendar),
              let endComponents = end.components(calendar: calendar),
              let span = ReminderRules.span(for: ReminderSchedule(start: startComponents, due: endComponents), calendar: calendar),
              span.start >= span.end
        else { return }
        if changedStart {
            end.date = start.date
            if start.hasTime && end.hasTime {
                end.date = start.date.addingTimeInterval(3600)
            }
        } else {
            start.date = end.date
            if start.hasTime && end.hasTime {
                start.date = end.date.addingTimeInterval(-3600)
            }
        }
    }
}

/// The info popover, edited in place like the system app. Changes are saved when it closes.
struct ReminderInfoView: View {
    let item: ReminderItem

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @ViewState private var draft: ReminderDraft

    init(item: ReminderItem) {
        self.item = item
        _draft = ViewState(initialValue: ReminderDraft(item: item, now: Date(), calendar: .autoupdatingCurrent))
    }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $draft.title, prompt: Text("Title"), axis: .vertical)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .labelsHidden()
                TextField("Notes", text: $draft.notes, prompt: Text("Notes"), axis: .vertical)
                    .lineLimit(1...6)
                    .labelsHidden()
                TextField("URL", text: $draft.urlText, prompt: Text("URL"))
                    .labelsHidden()
            }

            Section {
                ScheduleFieldRows(title: "Start", symbol: "calendar.badge.clock", field: $draft.start, defaultDay: defaultDay(for: .start))
            }
            .onChange(of: draft.start) { draft.keepOrder(changedStart: true, calendar: store.calendar) }

            Section {
                ScheduleFieldRows(title: "End", symbol: "calendar", field: $draft.end, defaultDay: defaultDay(for: .end))
            }
            .onChange(of: draft.end) { draft.keepOrder(changedStart: false, calendar: store.calendar) }

            Section {
                Picker("Priority", selection: $draft.priority) {
                    Text("None").tag(ReminderPriority.none)
                    Text("Low").tag(ReminderPriority.low)
                    Text("Medium").tag(ReminderPriority.medium)
                    Text("High").tag(ReminderPriority.high)
                }
                Picker("List", selection: $draft.listID) {
                    ForEach(movableLists) { list in
                        Text(list.title).tag(list.id)
                    }
                }
                .disabled(movableLists.count < 2)
            }
        }
        .formStyle(.grouped)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .disabled(!(store.list(item.listID)?.isWritable ?? false))
        .onDisappear(perform: save)
    }

    private enum Field { case start, end }

    private func defaultDay(for field: Field) -> Date {
        let other = field == .start ? draft.end : draft.start
        return other.isOn ? store.calendar.startOfDay(for: other.date) : store.calendar.startOfDay(for: store.now)
    }

    private var movableLists: [ReminderList] {
        let sourceID = store.list(item.listID)?.sourceID
        return store.lists.filter { $0.id == item.listID || ($0.isWritable && $0.sourceID == sourceID) }
    }

    private func save() {
        let changes = draft.changes(from: item, calendar: store.calendar)
        guard !changes.isEmpty else { return }
        store.apply(changes, to: item.id, undoManager: model.undoManager, actionName: String(localized: "Edit Reminder"))
    }
}

/// A date toggle with optional date and time pickers.
struct ScheduleFieldRows: View {
    let title: LocalizedStringKey
    let symbol: String
    @Binding var field: ScheduleField
    let defaultDay: Date

    @Environment(\.calendar) private var calendar

    var body: some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: symbol)
        }
        if field.isOn {
            // The toggle rows carry the labels, so the pickers sit alone on the trailing side.
            pickerRow(.date, label: "Date")
            Toggle(isOn: hasTime) {
                Label("Time", systemImage: "clock")
            }
            if field.hasTime {
                pickerRow(.hourAndMinute, label: "Time")
            }
        }
    }

    private func pickerRow(_ components: DatePickerComponents, label: LocalizedStringKey) -> some View {
        HStack {
            Spacer()
            DatePicker(label, selection: $field.date, displayedComponents: components)
                .labelsHidden()
        }
    }

    private var isOn: Binding<Bool> {
        Binding(
            get: { field.isOn },
            set: { newValue in
                if newValue && !field.isOn {
                    field.date = defaultDay
                    field.hasTime = false
                }
                field.isOn = newValue
            }
        )
    }

    /// Turning the time on starts at the next whole hour on the chosen day.
    private var hasTime: Binding<Bool> {
        Binding(
            get: { field.hasTime },
            set: { newValue in
                if newValue && !field.hasTime {
                    let day = calendar.startOfDay(for: field.date)
                    let hour = min(calendar.component(.hour, from: Date()) + 1, 23)
                    field.date = calendar.date(byAdding: .hour, value: hour, to: day) ?? field.date
                    field.timeZone = nil
                } else if !newValue {
                    field.date = calendar.startOfDay(for: field.date)
                }
                field.hasTime = newValue
            }
        )
    }
}
