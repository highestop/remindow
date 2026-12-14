import SwiftUI

/// A colored smart-list tile, as at the top of the system Reminders sidebar, laid out in one row:
/// glyph, title, and count. Every tile has the same height.
struct SmartListTile: View {
    let smartList: SmartList
    let count: Int
    let isSelected: Bool
    let day: Int
    let action: () -> Void

    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                glyph
                    .frame(width: 22, height: 20)
                Text(smartList.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if smartList.showsCount {
                    Text(count, format: .number)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(smartList.color.gradient)
                    .opacity(appearsActive ? 1 : 0.6)
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.22), lineWidth: 3)
                        .padding(-4)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        // Label the button itself so it keeps its press action for VoiceOver and automation.
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private var glyph: some View {
        if let symbol = smartList.symbol {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
        } else {
            CalendarDayGlyph(day: day)
        }
    }

    private var accessibilityText: String {
        smartList.showsCount
            ? String(localized: "\(smartList.titleText), \(count) reminders")
            : smartList.titleText
    }
}

/// A small calendar page with the current day number, like the system Today glyph.
struct CalendarDayGlyph: View {
    let day: Int

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(lineWidth: 1.8)
            Rectangle()
                .frame(height: 1.8)
                .padding(.top, 5)
            Text(day, format: .number)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .padding(.top, 7.5)
        }
        .frame(width: 21, height: 20)
    }
}
