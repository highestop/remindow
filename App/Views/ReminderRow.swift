import SwiftUI

struct ReminderRow: View {
    let entry: FocusEntry
    let filter: FocusFilter
    let expanded: Bool
    let isCompleting: Bool
    let toggle: () -> Void
    let complete: (() -> Void)?
    @ViewState private var titleIsTruncated = false
    @ViewState private var hoveringComplete = false

    private var item: ReminderItem { entry.item }
    private var showsCompletedMark: Bool { filter == .all && item.isCompleted }
    private var hasLeadingSymbol: Bool { complete != nil || showsCompletedMark }
    private var title: String { item.title.isEmpty ? String(localized: "Untitled") : item.title }
    private var listColor: Color {
        guard let rgb = item.color else { return .accentColor }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private var focusPeriod: String? {
        guard let start = entry.startDay, let end = entry.dueDay else { return nil }
        if start == end { return end.formatted(date: .abbreviated, time: .omitted) }
        return Date.IntervalFormatStyle(date: .abbreviated, time: .omitted).format(start..<end)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if let complete {
                    completeButton(action: complete)
                        .padding(.leading, 10)
                        .padding(.top, 9)
                } else if showsCompletedMark {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(.green)
                        .frame(width: 21, height: 20)
                        .padding(.leading, 10)
                        .padding(.top, 9)
                        .accessibilityLabel("Completed")
                }
                Button(action: toggle) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                if let level = item.priorityLevel {
                                    Text(level.marks)
                                        .foregroundStyle(level == .high ? Color.red : .secondary)
                                        .accessibilityLabel(level.label)
                                }
                                Text(title)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .onPreferenceChange(Text.LayoutKey.self) { layouts in
                                        titleIsTruncated = layouts.first?.layout.isTruncated ?? false
                                    }
                            }
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                                .accessibilityHidden(true)
                        }
                        if !expanded {
                            VStack(alignment: .leading, spacing: 3) {
                                if entry.due != nil || filter == .completed || !item.rules.isEmpty {
                                    schedule
                                }
                                metadata
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                    }
                    .padding(.leading, hasLeadingSymbol ? 8 : 12)
                    .padding(.trailing, 12)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
                .accessibilityHint("Show or hide reminder details")
            }

            if expanded { details }
        }
        .background(.primary.opacity(expanded ? 0.06 : 0), in: .rect(cornerRadius: 12))
    }

    private func completeButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // Match the title line height so the circle stays centered on the title across font sizes.
                Text(" ")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .hidden()
                    .accessibilityHidden(true)
                ZStack {
                    if isCompleting {
                        Circle().fill(listColor)
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Circle()
                            .fill(hoveringComplete ? listColor.opacity(0.14) : .clear)
                            .overlay {
                                Circle().strokeBorder(
                                    hoveringComplete ? listColor : .secondary.opacity(0.55),
                                    lineWidth: 1.5
                                )
                            }
                        if hoveringComplete {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(listColor.opacity(0.85))
                        }
                    }
                }
                .frame(width: 17, height: 17)
            }
            .frame(minWidth: 21, minHeight: 20)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isCompleting)
        .onHover { hoveringComplete = $0 }
        .help("Mark as Completed")
        .accessibilityLabel("Mark as Completed")
        .accessibilityValue(title)
    }

    private var schedule: some View {
        HStack(spacing: 5) {
            if let focusPeriod {
                Text(focusPeriod).truncationMode(.middle)
                if entry.timed, let due = entry.due {
                    Text(due, format: .dateTime.hour().minute()).monospacedDigit()
                }
            }
            if let rule = item.rules.first {
                Image(systemName: "repeat").accessibilityLabel("Repeat")
                if item.rules.count == 1 {
                    Text(rule.summary)
                } else {
                    Text("\(item.rules.count) repeat rules")
                }
            }
            if filter == .completed {
                if let completed = item.completionDate {
                    Image(systemName: "checkmark.circle").accessibilityLabel("Completed")
                    Text(completed.formatted(date: entry.due == nil ? .abbreviated : .omitted, time: .shortened))
                        .monospacedDigit()
                } else if entry.due == nil {
                    Text("Unknown completion date")
                }
            }
        }
        .minimumScaleFactor(0.9)
    }

    private var listDot: some View {
        Circle().fill(listColor).frame(width: 8, height: 8)
            .overlay(Circle().stroke(.primary.opacity(0.1), lineWidth: 0.5))
            .accessibilityHidden(true)
    }

    private var metadata: some View {
        HStack(spacing: 5) {
            listDot
            Text(item.list).truncationMode(.middle)
            if !(item.notes ?? "").isEmpty { Image(systemName: "note.text").accessibilityLabel("Notes") }
            if item.url != nil { Image(systemName: "link").accessibilityLabel("URL") }
            if item.location != nil { Image(systemName: "mappin").accessibilityLabel("Location") }
            if !item.alarms.isEmpty { Image(systemName: "bell").accessibilityLabel("Alert") }
            if filter == .all, let created = item.creationDate {
                Spacer(minLength: 4)
                let time = created.formatted(date: .omitted, time: .shortened)
                Text(time)
                    .monospacedDigit()
                    .fixedSize()
                    .help("Created")
                    .accessibilityLabel("Created at \(time)")
            }
        }
    }

    private var details: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 7) {
            if titleIsTruncated { field("Title", title) }
            field("Focus period", focusPeriod)
            if let due = entry.due {
                field("Due", due.formatted(date: .abbreviated, time: entry.timed ? .shortened : .omitted))
                if entry.timed, let zone = item.due?.timeZone, zone != TimeZone.current {
                    field("Original time zone", zone.identifier)
                }
            }
            if let created = item.creationDate {
                field("Created", created.formatted(date: .abbreviated, time: .shortened))
            }
            if item.isCompleted, let completed = item.completionDate {
                field("Completed", completed.formatted(date: .abbreviated, time: .shortened))
            }
            let listName = [item.account, item.list].filter { !$0.isEmpty }.joined(separator: " › ")
            if !listName.isEmpty {
                GridRow {
                    Text("List").foregroundStyle(.secondary).fixedSize()
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        listDot
                        Text(listName).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let level = item.priorityLevel { field("Priority", level.label) }
            field("Repeat", item.rules.map(\.detail).joined(separator: "\n"))
            field("Alert", item.alarms.joined(separator: "\n"))
            field("Location", item.location)
            field("Notes", item.notes)
            if let url = item.url, !url.absoluteString.isEmpty {
                GridRow {
                    Text("URL").foregroundStyle(.secondary).fixedSize()
                    Link(destination: url) {
                        Text(verbatim: url.absoluteString)
                            .multilineTextAlignment(.leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.callout)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, hasLeadingSymbol ? 39 : 12)
        .padding(.trailing, 12)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private func field(_ name: LocalizedStringKey, _ text: String?) -> some View {
        if let text, !text.isEmpty {
            GridRow {
                Text(name).foregroundStyle(.secondary).fixedSize()
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private extension ReminderItem.Priority {
    var marks: String {
        switch self {
        case .high: "!!!"
        case .medium: "!!"
        case .low: "!"
        }
    }

    var label: String {
        switch self {
        case .high: String(localized: "High")
        case .medium: String(localized: "Medium")
        case .low: String(localized: "Low")
        }
    }
}
