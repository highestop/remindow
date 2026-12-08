import SwiftUI

struct ReminderRow: View {
    let item: ReminderItem
    let list: ReminderList?
    let today: Day
    let showsList: Bool
    let isBusy: Bool
    let isSelected: Bool
    let select: () -> Void
    let complete: () -> Void
    let edit: () -> Void
    let delete: () -> Void

    @UIState private var isHovered = false
    @FocusState private var detailFocused: Bool
    @AccessibilityFocusState private var detailAccessibilityFocused: Bool

    private var showsDetails: Bool {
        isHovered || isSelected || detailFocused || detailAccessibilityFocused
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            completionButton
            Button(action: select) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    titleAndMetadata
                    if let deadline {
                        Text(deadline)
                            .font(.system(size: 11, weight: .medium)).monospacedDigit()
                            .foregroundStyle(item.isCompleted ? Color.secondary : deadlineColor(item, today: today))
                            .fixedSize()
                    }
                }
                .padding(.top, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded(edit))
            .accessibilityLabel("选择事项：\(item.title)")
            .accessibilityValue(accessibilityDetails)
            .accessibilityIdentifier("select.\(item.id)")

            Button(action: edit) {
                Image(systemName: "info.circle")
                    .font(.system(size: 14))
                    .frame(width: 22, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .focused($detailFocused)
            .accessibilityFocused($detailAccessibilityFocused)
            .opacity(showsDetails ? 1 : 0)
            .accessibilityHidden(false)
            .help("查看详情（回车或双击）")
            .accessibilityLabel("查看详情：\(item.title)")
            .accessibilityIdentifier("edit.\(item.id)")
            .disabled(isBusy)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 7)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(isHovered ? 0.035 : 0))
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    private var completionButton: some View {
        Button(action: complete) {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: item.isCompleted ? "checkmark.square.fill" : "square")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(item.isCompleted ? Color.accentColor : Color.secondary)
                }
            }
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy || list?.isWritable != true)
        .help(item.isCompleted ? "恢复未完成" : "标记完成")
        .accessibilityLabel(item.isCompleted ? "恢复未完成：\(item.title)" : "完成：\(item.title)")
        .accessibilityIdentifier("complete.\(item.id)")
    }

    private var titleAndMetadata: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title.isEmpty ? "未命名事项" : item.title)
                .font(.system(size: 14, weight: .medium))
                .strikethrough(item.isCompleted)
                .foregroundStyle(item.isCompleted ? Color.secondary : Color.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !item.notes.isEmpty {
                Text(item.notes)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let metadata {
                metadata.font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metadata: Text? {
        var parts: [Text] = []
        if showsList, let list {
            let dot = Text(verbatim: "●").font(.system(size: 7)).baselineOffset(1).foregroundColor(reminderColor(list.colorHex))
            parts.append(dot + Text(verbatim: "  \(list.title)"))
        }
        if let dates = scheduleDates { parts.append(Text(verbatim: dates)) }
        if item.hasRecurrence { parts.append(Text(Image(systemName: "repeat"))) }
        if list?.isWritable != true { parts.append(Text(Image(systemName: "lock"))) }
        guard let first = parts.first else { return nil }
        // Keep a single wrapping line for long list names at narrow window widths.
        return parts.dropFirst().reduce(first) { $0 + Text(verbatim: "  ·  ") + $1 }
    }

    private var scheduleDates: String? {
        if let start = item.start, let due = item.due, start != due {
            let sameMonth = start.year == due.year && start.month == due.month
            let last = sameMonth ? "\(due.day) 日" : shortReminderDay(due, relativeTo: today, usesRelativeDate: false)
            return "\(shortReminderDay(start, relativeTo: today, usesRelativeDate: false)) 至 \(last)"
        }
        if let due = item.due {
            return due == today && !item.isCompleted ? nil : shortReminderDay(due, relativeTo: today)
        }
        return reminderDateText(item, today: today)
    }

    private var deadline: String? {
        switch item.status(on: today) {
        case .overdue, .needsReview: return deadlineText(item, today: today)
        case .focus: return item.kind == .range ? deadlineText(item, today: today) : nil
        case .completed:
            return item.completionDate.map { "\(shortReminderDay(Day($0), relativeTo: today))完成" }
        default: return nil
        }
    }

    private var accessibilityDetails: String {
        var details = [reminderDateText(item, today: today)]
        if let deadline { details.append(deadline) }
        if let list { details.append(list.title) }
        if !item.notes.isEmpty { details.append(item.notes) }
        if item.hasRecurrence { details.append("系统重复事项") }
        if list?.isWritable != true { details.append("只读") }
        return details.joined(separator: "，")
    }
}
