import AppKit
import QuartzCore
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
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// AppKit counterpart of `ListIcon` for zero-overhead sidebar rows.
final class ListIconView: NSView {
    private let gradientLayer = CAGradientLayer()
    private let glyphView = NSImageView()
    private var badgeColor: NSColor = RemindersPalette.blue

    init(size: CGFloat = 24) {
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: size).isActive = true
        heightAnchor.constraint(equalToConstant: size).isActive = true

        gradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        gradientLayer.cornerRadius = size / 2
        layer?.addSublayer(gradientLayer)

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

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = bounds.width / 2
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    func update(color: CGColor) {
        badgeColor = NSColor(cgColor: color) ?? RemindersPalette.blue
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let srgb = badgeColor.usingColorSpace(.sRGB) ?? badgeColor
            let top = srgb.blended(withFraction: 0.14, of: .white) ?? srgb
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradientLayer.colors = [top.cgColor, srgb.cgColor]
            CATransaction.commit()
        }
    }
}

/// The twelve list colors offered when creating or editing a list, matching `RemindersUICore`.
enum ListPalette {
    static let colors: [NSColor] = [
        RemindersPalette.red,
        RemindersPalette.orange,
        RemindersPalette.yellow,
        RemindersPalette.green,
        RemindersPalette.lightBlue,
        RemindersPalette.blue,
        RemindersPalette.indigo,
        RemindersPalette.pink,
        RemindersPalette.purple,
        RemindersPalette.brown,
        RemindersPalette.gray,
        RemindersPalette.rose,
    ]

    static let names: [LocalizedStringKey] = [
        "Red", "Orange", "Yellow", "Green",
        "Light Blue", "Blue", "Indigo", "Pink",
        "Purple", "Brown", "Gray", "Rose",
    ]

    static func cgColor(_ color: NSColor) -> CGColor {
        var resolved = color
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved.cgColor
    }

    /// The palette index whose color is closest to `color`, if any is close enough to count as the same.
    static func index(matching color: CGColor) -> Int? {
        guard let target = NSColor(cgColor: color)?.usingColorSpace(.sRGB) else { return nil }
        var best: (index: Int, distance: CGFloat)?
        let light = NSAppearance(named: .aqua)
        for (index, candidate) in colors.enumerated() {
            var value: NSColor?
            light?.performAsCurrentDrawingAppearance {
                value = candidate.usingColorSpace(.sRGB)
            }
            guard let value else { continue }
            let distance = abs(value.redComponent - target.redComponent)
                + abs(value.greenComponent - target.greenComponent)
                + abs(value.blueComponent - target.blueComponent)
            if distance < (best?.distance ?? .greatestFiniteMagnitude) {
                best = (index, distance)
            }
        }
        guard let best, best.distance < 0.22 else { return nil }
        return best.index
    }
}
