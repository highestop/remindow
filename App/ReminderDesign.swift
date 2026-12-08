import AppKit
import SwiftUI

/// Shared visual roles for the app's content. Standard controls keep their system behavior.
enum ReminderDesign {
    enum TypeStyle {
        static let pageTitle = Font.largeTitle.weight(.bold)
        static let fieldTitle = Font.title2.weight(.semibold)
        static let sectionTitle = Font.headline
        static let itemTitle = Font.body.weight(.medium)
        static let body = Font.callout
        static let label = Font.callout.weight(.medium)
        static let metadata = Font.caption
        static let micro = Font.caption2.weight(.medium)
    }

    enum Space {
        static let xSmall: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let page: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 8
        static let panel: CGFloat = 12
    }

    static let accent = Color.accentColor
    static let canvas = Color(nsColor: .textBackgroundColor)
    static let separator = Color(nsColor: .separatorColor)
    static let warning = Color(nsColor: .systemRed)
    static let panel = Color.primary.opacity(0.045)
    static let hover = Color.primary.opacity(0.06)
    static let iconTarget: CGFloat = 26
    static let completionSize: CGFloat = 17
    static let dayNumberSize: CGFloat = 23
}

struct ReminderHeading<Detail: View>: View {
    enum Level {
        case page, section
    }

    let title: String
    var level: Level = .page
    var identifier = ""
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        VStack(alignment: .leading, spacing: ReminderDesign.Space.xSmall) {
            Text(title)
                .font(level == .page ? ReminderDesign.TypeStyle.pageTitle : ReminderDesign.TypeStyle.sectionTitle)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            detail()
                .font(level == .page ? ReminderDesign.TypeStyle.body : ReminderDesign.TypeStyle.metadata)
                .foregroundStyle(.secondary)
        }
    }
}

struct ReminderCompletionButton: View {
    let item: ReminderItem
    let isWritable: Bool
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                } else {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: ReminderDesign.completionSize, weight: .medium))
                        .foregroundStyle(item.isCompleted ? ReminderDesign.accent : Color.secondary)
                }
            }
            .frame(width: ReminderDesign.iconTarget, height: ReminderDesign.iconTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(isBusy || !isWritable)
        .help(item.isCompleted ? "恢复未完成" : "标记完成")
        .accessibilityLabel(item.isCompleted ? "恢复未完成：\(item.displayTitle)" : "完成：\(item.displayTitle)")
        .accessibilityValue(isBusy ? "正在更新" : isWritable ? "" : "只读")
        .accessibilityIdentifier("complete.\(item.id)")
    }
}

struct ReminderItemTitle: View {
    let item: ReminderItem
    var compact = false

    var body: some View {
        Text(item.displayTitle)
            .font(compact ? ReminderDesign.TypeStyle.metadata.weight(.medium) : ReminderDesign.TypeStyle.itemTitle)
            .strikethrough(item.isCompleted)
            .foregroundStyle(item.isCompleted ? Color.secondary : .primary)
    }
}

extension ReminderItem {
    var displayTitle: String { title.isEmpty ? "未命名事项" : title }
}

struct ReminderListDot: View {
    let color: Color

    var body: some View {
        Circle().fill(color).frame(width: 6, height: 6).accessibilityHidden(true)
    }
}

struct ReminderIconButton: View {
    let title: String
    let symbol: String
    var help: String?
    var bordered = false
    let action: () -> Void

    var body: some View {
        if bordered {
            button.buttonStyle(.bordered).controlSize(.small)
        } else {
            button.buttonStyle(.borderless)
        }
    }

    private var button: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(ReminderDesign.TypeStyle.label)
                .frame(minWidth: ReminderDesign.iconTarget, minHeight: ReminderDesign.iconTarget)
                .contentShape(Rectangle())
        }
        .help(help ?? title)
        .accessibilityLabel(title)
    }
}

struct ReminderDateNavigation: View {
    let previousDisabled: Bool
    let nextDisabled: Bool
    let previousID: String
    let todayID: String
    let nextID: String
    let step: (Int) -> Void
    let today: () -> Void

    var body: some View {
        HStack(spacing: ReminderDesign.Space.xSmall) {
            arrow(-1, disabled: previousDisabled).accessibilityIdentifier(previousID)
            todayButton.buttonStyle(.bordered).controlSize(.small).accessibilityIdentifier(todayID)
            arrow(1, disabled: nextDisabled).accessibilityIdentifier(nextID)
        }
    }

    private var todayButton: some View {
        Button(action: today) {
            Text("今天").font(ReminderDesign.TypeStyle.label)
                .frame(minHeight: ReminderDesign.iconTarget)
        }
        .help("回到今天")
    }

    private func arrow(_ direction: Int, disabled: Bool) -> some View {
        ReminderIconButton(title: direction < 0 ? "上个月" : "下个月",
                           symbol: direction < 0 ? "chevron.left" : "chevron.right",
                           bordered: true) { step(direction) }
            .disabled(disabled)
    }
}

struct ReminderDayNumber: View {
    let day: Day
    let isToday: Bool
    let isSelected: Bool

    var body: some View {
        Text(day.day.formatted())
            .font(ReminderDesign.TypeStyle.body.weight(isToday || isSelected ? .semibold : .regular))
            .monospacedDigit()
            .frame(width: ReminderDesign.dayNumberSize, height: ReminderDesign.dayNumberSize)
            .background {
                if isToday {
                    Circle().strokeBorder(ReminderDesign.accent, lineWidth: 1)
                }
            }
    }
}

struct ReminderFeedback<Actions: View>: View {
    enum Tone {
        case information, error, completion

        var symbol: String {
            switch self {
            case .information: return "info.circle"
            case .error: return "exclamationmark.circle.fill"
            case .completion: return "checkmark.circle.fill"
            }
        }

        var color: Color {
            switch self {
            case .information: return .secondary
            case .error: return ReminderDesign.warning
            case .completion: return ReminderDesign.accent
            }
        }
    }

    let message: String
    let tone: Tone
    var symbol: String?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: ReminderDesign.Space.small) {
            Image(systemName: symbol ?? tone.symbol)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(message)
                .lineLimit(tone == .completion ? 1 : nil)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            actions()
        }
        .font(ReminderDesign.TypeStyle.body)
        .padding(ReminderDesign.Space.small)
        .reminderPanel()
    }
}

extension ReminderFeedback where Actions == EmptyView {
    init(message: String, tone: Tone) {
        self.init(message: message, tone: tone, actions: { EmptyView() })
    }
}

struct ReminderSheetActions: View {
    var cancelTitle = "取消"
    var saveTitle: String?
    var saveID = ""
    var isBusy = false
    var canSave = false
    let cancel: () -> Void
    var save: () -> Void = {}

    var body: some View {
        HStack(spacing: ReminderDesign.Space.small) {
            if isBusy { ProgressView().controlSize(.small) }
            Spacer(minLength: 0)
            Button(cancelTitle, action: cancel)
                .keyboardShortcut(.cancelAction)
                .disabled(isBusy)
            if let saveTitle {
                Button(isBusy ? "正在保存…" : saveTitle, action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave || isBusy)
                    .accessibilityIdentifier(saveID)
            }
        }
        .controlSize(.regular)
    }
}

extension View {
    func reminderPanel() -> some View {
        background(ReminderDesign.panel, in: RoundedRectangle(cornerRadius: ReminderDesign.Radius.panel))
    }

    func reminderSelection(_ selected: Bool, hovered: Bool = false, outlined: Bool = true) -> some View {
        background {
            RoundedRectangle(cornerRadius: ReminderDesign.Radius.control)
                .fill(selected ? ReminderDesign.accent.opacity(0.15) : hovered ? ReminderDesign.hover : .clear)
        }
        .overlay {
            if selected && outlined {
                RoundedRectangle(cornerRadius: ReminderDesign.Radius.control)
                    .strokeBorder(ReminderDesign.accent.opacity(0.65), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}
