import AppKit
import SwiftUI

/// A list's colored circle with the list glyph, as in the system sidebar.
struct ListIcon: View {
    let color: Color
    var size: CGFloat = 24

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "list.bullet")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// AppKit counterpart of `ListIcon` for zero-overhead sidebar rows.
final class ListIconView: NSView {
    private let glyphView = NSImageView()
    private var badgeColor: NSColor = RemindersPalette.blue

    init(size: CGFloat = 24) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: size).isActive = true
        heightAnchor.constraint(equalToConstant: size).isActive = true

        layer?.cornerRadius = size / 2

        let config = NSImage.SymbolConfiguration(pointSize: size * 0.46, weight: .bold)
        glyphView.image = NSImage(systemSymbolName: "list.bullet", accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        glyphView.contentTintColor = .white
        glyphView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyphView)
        NSLayoutConstraint.activate([
            glyphView.centerXAnchor.constraint(equalTo: centerXAnchor),
            glyphView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColor()
    }

    func update(color: NSColor) {
        badgeColor = color
        applyColor()
    }

    private func applyColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = badgeColor.cgColor
        }
    }
}

/// Display and storage colors are distinct. EventKit can return a system color
/// for a preset even when Reminders draws it with a different adaptive tint.
enum ListPalette {
    static let swatches: [(name: LocalizedStringKey, color: NSColor, system: NSColor?)] = [
        ("Red", RemindersPalette.red, .systemRed),
        ("Orange", RemindersPalette.orange, .systemOrange),
        ("Yellow", RemindersPalette.yellow, .systemYellow),
        ("Green", RemindersPalette.green, .systemGreen),
        ("Light Blue", RemindersPalette.lightBlue, nil),
        ("Blue", RemindersPalette.blue, .systemBlue),
        ("Indigo", RemindersPalette.indigo, .systemIndigo),
        ("Pink", RemindersPalette.pink, .systemPink),
        ("Purple", RemindersPalette.purple, .systemPurple),
        ("Brown", RemindersPalette.brown, .systemBrown),
        ("Gray", RemindersPalette.gray, .systemGray),
        ("Rose", RemindersPalette.rose, nil),
    ]

    static func cgColor(_ color: NSColor) -> CGColor {
        var resolved = color
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved.cgColor
    }

    private static let presets: [(stored: NSColor, display: NSColor)] = swatches.flatMap { swatch in
        [swatch.color, swatch.system].compactMap { color in
            guard let color, let stored = NSColor(cgColor: cgColor(color)) else { return nil }
            return (stored, swatch.color)
        }
    }

    static func displayColor(for color: CGColor) -> NSColor {
        guard let original = NSColor(cgColor: color) else { return RemindersPalette.blue }
        guard let rgb = original.usingColorSpace(.sRGB), rgb.alphaComponent == 1 else { return original }
        // Allow for round-off when EventKit stores 8-bit components. Keep custom colors intact.
        let tolerance: CGFloat = 2.0 / 255
        return presets.first { preset in
            abs(rgb.redComponent - preset.stored.redComponent) <= tolerance &&
            abs(rgb.greenComponent - preset.stored.greenComponent) <= tolerance &&
            abs(rgb.blueComponent - preset.stored.blueComponent) <= tolerance
        }?.display ?? original
    }
}
