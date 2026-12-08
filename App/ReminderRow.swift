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
                titleAndMetadata
                    .padding(.top, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded(edit))
            .accessibilityLabel("选择事项：\(item.title)")
            .accessibilityValue(accessibilityDetails)
            .accessibilityIdentifier("select.\(item.id)")

            Button(action: edit) {
                Image(systemName: "info.circle")
                    .font(.system(size: 13))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .focused($detailFocused)
            .accessibilityFocused($detailAccessibilityFocused)
            .opacity(showsDetails ? 1 : 0)
            .accessibilityHidden(false)
            .help("编辑详情（回车或双击）")
            .accessibilityLabel("编辑：\(item.title)")
            .accessibilityIdentifier("edit.\(item.id)")
            .disabled(isBusy)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.accentColor.opacity(isSelected ? 0.08 : 0))
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    private var completionButton: some View {
        Button(action: complete) {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small).frame(width: 16, height: 16)
                } else {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .light))
                        .foregroundStyle(item.isCompleted ? Color.accentColor : Color.secondary)
                }
            }
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy || list?.isWritable != true)
        .accessibilityLabel(item.isCompleted ? "恢复未完成：\(item.title)" : "完成：\(item.title)")
        .accessibilityIdentifier("complete.\(item.id)")
    }

    private var titleAndMetadata: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title.isEmpty ? "未命名事项" : item.title)
                .font(.system(size: 13, weight: .regular))
                .strikethrough(item.isCompleted)
                .foregroundStyle(item.isCompleted ? Color.secondary : Color.primary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

            if !item.notes.isEmpty {
                Text(item.notes)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }

            if let metadataText {
                metadataText
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metadataText: Text? {
        var parts: [Text] = []
        if showsList, let list {
            parts.append(Text(list.title).foregroundColor(.secondary))
        }
        if let dateSummary {
            parts.append(Text(dateSummary).foregroundColor(dateColor))
        }
        if item.hasRecurrence {
            parts.append(Text(Image(systemName: "repeat")).foregroundColor(.secondary))
        }
        if list?.isWritable != true {
            parts.append(Text(Image(systemName: "lock")).foregroundColor(.secondary))
        }
        guard let first = parts.first else { return nil }
        // One Text allows the list and date to wrap together at narrow widths.
        return parts.dropFirst().reduce(first) { $0 + Text(" · ").foregroundColor(.secondary) + $1 }
    }

    private func rangeDateText(_ start: Day, _ due: Day) -> String {
        let includeYear = start.year != today.year || due.year != today.year
        func label(_ day: Day) -> String {
            includeYear ? "\(day.year)/\(day.month)/\(day.day)" : "\(day.month)/\(day.day)"
        }
        return "\(label(start)) — \(label(due))"
    }

    private var dateSummary: String? {
        var parts: [String] = []
        if item.kind == .range, let start = item.start, let due = item.due {
            parts.append(rangeDateText(start, due))
            if !item.isCompleted {
                if item.status(on: today) == .needsReview {
                    parts.append("日期需检查")
                } else {
                    let remaining = Calendar(identifier: .gregorian)
                        .dateComponents([.day], from: today.date, to: due.date).day ?? 0
                    if remaining < 0 { parts.append("已过期 \(-remaining) 天") }
                    else if remaining == 0 { parts.append("今天截止") }
                    else if remaining == 1 { parts.append("明天截止") }
                    else { parts.append("还有 \(remaining) 天截止") }
                }
            }
        } else if let due = item.due {
            if due != today { parts.append(shortReminderDay(due, relativeTo: today)) }
        } else if let start = item.start {
            parts.append("\(shortReminderDay(start, relativeTo: today)) 开始 · 未设截止")
        } else {
            parts.append("未安排日期")
        }
        if item.isCompleted {
            parts.append(item.completionDate.map { "\(shortReminderDay(Day($0), relativeTo: today))完成" } ?? "已完成")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var dateColor: Color {
        if item.status(on: today) == .overdue { return .red }
        if item.kind == .range && item.status(on: today) == .focus && item.due == today { return .orange }
        return .secondary
    }

    private var accessibilityDetails: String {
        var details = [reminderDateText(item, today: today)]
        if let list { details.append(list.title) }
        if !item.notes.isEmpty { details.append(item.notes) }
        if item.hasRecurrence { details.append("系统重复事项") }
        if list?.isWritable != true { details.append("只读") }
        return details.joined(separator: "，")
    }
}
