import SwiftUI

struct ReminderRow: View {
    let item: ReminderItem
    let list: ReminderList?
    let today: Day
    let showsList: Bool
    var sameDueDay = false
    let isBusy: Bool
    let isSelected: Bool
    let select: () -> Void
    let complete: () -> Void
    let edit: () -> Void

    @UIState private var isHovered = false
    @FocusState private var detailFocused: Bool
    @AccessibilityFocusState private var detailAccessibilityFocused: Bool

    private var showsDetails: Bool {
        isHovered || isSelected || detailFocused || detailAccessibilityFocused
    }

    var body: some View {
        HStack(alignment: .top, spacing: ReminderDesign.Space.small) {
            ReminderCompletionButton(item: item, isWritable: list?.isWritable == true,
                                     isBusy: isBusy, action: complete)
            Button(action: select) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    titleAndMetadata
                    if let deadline {
                        Text(deadline)
                            .font(ReminderDesign.TypeStyle.label).monospacedDigit()
                            .foregroundStyle(item.status(on: today) == .overdue ? ReminderDesign.warning : Color.secondary)
                            .fixedSize()
                            .help("截止时间")
                    }
                }
                .padding(.top, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded(edit))
            .accessibilityLabel("选择事项：\(item.displayTitle)")
            .accessibilityValue(accessibilityDetails)
            .accessibilityIdentifier("select.\(item.id)")

            ReminderIconButton(title: "查看详情：\(item.displayTitle)", symbol: "ellipsis.circle",
                               help: "查看详情（回车或双击）", action: edit)
            .focused($detailFocused)
            .accessibilityFocused($detailAccessibilityFocused)
            .opacity(showsDetails ? 1 : 0)
            .accessibilityHidden(false)
            .accessibilityIdentifier("edit.\(item.id)")
            .disabled(isBusy)
        }
        .padding(ReminderDesign.Space.small)
        .overlay(alignment: .bottomLeading) {
            Divider()
                .padding(.leading, ReminderDesign.iconTarget + ReminderDesign.Space.large)
                .padding(.trailing, ReminderDesign.iconTarget)
                .opacity(isSelected || isHovered ? 0 : 0.65)
                .allowsHitTesting(false)
        }
        .reminderSelection(isSelected, hovered: isHovered, outlined: false)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }

    private var titleAndMetadata: some View {
        VStack(alignment: .leading, spacing: 4) {
            ReminderItemTitle(item: item)
                .fixedSize(horizontal: false, vertical: true)

            if !item.notes.isEmpty {
                Text(item.notes)
                    .font(ReminderDesign.TypeStyle.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let metadata {
                metadata.font(ReminderDesign.TypeStyle.metadata).foregroundStyle(.secondary)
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
        if let start = item.start, start != item.due {
            parts.append(Text(verbatim: "\(shortReminderDay(start, relativeTo: today))开始"))
        }
        if item.due == nil {
            parts.append(Text(verbatim: item.start == nil ? "未安排日期" : "未设截止日期"))
        }
        if item.status(on: today) == .needsReview { parts.append(Text("日期需检查")) }
        if let completed = item.completionDate, item.isCompleted {
            parts.append(Text(verbatim: "\(shortReminderDay(Day(completed), relativeTo: today))完成"))
        }
        if item.hasRecurrence { parts.append(Text(Image(systemName: "repeat"))) }
        if list?.isWritable != true { parts.append(Text(Image(systemName: "lock"))) }
        guard let first = parts.first else { return nil }
        // Keep a single wrapping line for long list names at narrow window widths.
        return parts.dropFirst().reduce(first) { $0 + Text(verbatim: "  ·  ") + $1 }
    }

    private var deadline: String? {
        guard let due = item.due else { return nil }
        if sameDueDay { return item.displayedDueTime ?? "全天" }
        let day = shortReminderDay(due, relativeTo: today)
        if let time = item.displayedDueTime { return "\(day) \(time)" }
        return "\(day)截止"
    }

    private var accessibilityDetails: String {
        var details = [reminderDateText(item, today: today)]
        if let deadline { details.append("截止：\(deadline)") }
        if let list { details.append(list.title) }
        if !item.notes.isEmpty { details.append(item.notes) }
        if item.hasRecurrence { details.append("系统重复事项") }
        if list?.isWritable != true { details.append("只读") }
        return details.joined(separator: "，")
    }
}
