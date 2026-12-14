import AppKit
import SwiftUI

/// A list's colored circle with the list glyph, as in the system sidebar.
struct ListIcon: View {
    let color: Color
    var size: CGFloat = 24

    var body: some View {
        Circle()
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "list.bullet")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// The list colors offered when creating or editing a list.
enum ListPalette {
    static let colors: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen,
        .systemCyan, .systemBlue, .systemIndigo, .systemPink,
        .systemPurple, .systemBrown, .systemGray, .systemMint,
    ]

    static let names: [LocalizedStringKey] = [
        "Red", "Orange", "Yellow", "Green",
        "Cyan", "Blue", "Indigo", "Pink",
        "Purple", "Brown", "Gray", "Mint",
    ]

    static func cgColor(_ color: NSColor) -> CGColor {
        (color.usingColorSpace(.sRGB) ?? color).cgColor
    }

    /// The palette index whose color is closest to `color`, if any is close enough to count as the same.
    static func index(matching color: CGColor) -> Int? {
        guard let target = NSColor(cgColor: color)?.usingColorSpace(.sRGB) else { return nil }
        var best: (index: Int, distance: CGFloat)?
        for (index, candidate) in colors.enumerated() {
            guard let value = candidate.usingColorSpace(.sRGB) else { continue }
            let distance = abs(value.redComponent - target.redComponent)
                + abs(value.greenComponent - target.greenComponent)
                + abs(value.blueComponent - target.blueComponent)
            if distance < (best?.distance ?? .greatestFiniteMagnitude) {
                best = (index, distance)
            }
        }
        guard let best, best.distance < 0.12 else { return nil }
        return best.index
    }
}
