import AppKit

/// Standalone AppKit checks. No window, Reminders access, or user data is required.
@main
struct SidebarTests {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 60))
        let tile = SmartListTileView(smartList: .completed) {}
        host.addSubview(tile)
        tile.frame.origin = NSPoint(x: 10, y: 10)
        for count in [0, 2, 123] {
            tile.update(count: count, isSelected: count > 0, day: 14)
            tile.layoutSubtreeIfNeeded()
            let fields = tile.subviews.compactMap { $0 as? NSTextField }
            precondition(fields.contains { !$0.isHidden && $0.stringValue == String(count) })
            precondition(tile.accessibilityLabel()?.contains(String(count)) == true)
            for field in fields {
                let frame = tile.convert(field.frame, to: host)
                precondition(host.hitTest(NSPoint(x: frame.midX, y: frame.midY)) === tile)
                precondition(frame.width >= field.intrinsicContentSize.width - 1)
            }
        }

        for swatch in ListPalette.swatches {
            let stored = ListPalette.cgColor(swatch.color)
            precondition(ListPalette.displayColor(for: stored) == swatch.color)
        }
        let purple = ListPalette.displayColor(for: ListPalette.cgColor(.systemPurple))
        for (appearance, expected) in [(NSAppearance.Name.aqua, [192, 119, 219]), (.darkAqua, [213, 127, 245])] {
            NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                let color = purple.usingColorSpace(.sRGB)!
                let components = [color.redComponent, color.greenComponent, color.blueComponent]
                precondition(components.map { Int(($0 * 255).rounded()) } == expected)
            }
        }
        let custom = NSColor(srgbRed: 0.24, green: 0.38, blue: 0.91, alpha: 1)
        precondition(ListPalette.displayColor(for: custom.cgColor) == custom)
        print("Sidebar checks passed.")
    }
}
