import AppKit
import QuartzCore

/// A colored one-row smart-list tile for the AppKit sidebar: glyph, title, and count.
/// Uses native CALayer gradients and SF Pro Rounded typography to match system Reminders
/// while staying completely layout-free during sidebar hide/show animations.
final class SmartListTileView: NSView, NSAccessibilityButton {
    static let tileHeight: CGFloat = 40
    static let cornerRadius: CGFloat = 12

    let smartList: SmartList
    private let onSelect: () -> Void

    private var count: Int = 0
    private var day: Int = 1
    private var isSelectedTile = false
    private var isPressed = false

    private let backgroundLayer = CAGradientLayer()
    private let innerRimLayer = CAShapeLayer()
    private let selectionRingLayer = CAShapeLayer()

    private let symbolView = NSImageView()
    private let calendarGlyph = CalendarDayGlyphView()
    private let titleField = NSTextField(labelWithString: "")
    private let countField = NSTextField(labelWithString: "")

    private var windowObservers: [NSObjectProtocol] = []

    init(smartList: SmartList, onSelect: @escaping () -> Void) {
        self.smartList = smartList
        self.onSelect = onSelect
        super.init(frame: NSRect(x: 0, y: 0, width: 200, height: Self.tileHeight))
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false
        setUpLayers()
        setUpSubviews()
        applyAppearance()
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        windowObservers.forEach(NotificationCenter.default.removeObserver)
    }

    private func setUpLayers() {
        selectionRingLayer.fillColor = nil
        selectionRingLayer.lineWidth = 2.5
        selectionRingLayer.isHidden = true
        layer?.addSublayer(selectionRingLayer)

        backgroundLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        backgroundLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        backgroundLayer.cornerRadius = Self.cornerRadius
        backgroundLayer.cornerCurve = .continuous
        layer?.addSublayer(backgroundLayer)

        innerRimLayer.fillColor = nil
        innerRimLayer.lineWidth = 1.0
        layer?.addSublayer(innerRimLayer)
    }

    private func setUpSubviews() {
        let glyphContainer = NSView()
        glyphContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glyphContainer)

        if let symbol = smartList.symbol {
            let weight: NSFont.Weight = smartList == .completed ? .bold : .semibold
            let config = NSImage.SymbolConfiguration(pointSize: 15.5, weight: weight)
            symbolView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
            symbolView.contentTintColor = .white
            symbolView.translatesAutoresizingMaskIntoConstraints = false
            glyphContainer.addSubview(symbolView)
            NSLayoutConstraint.activate([
                symbolView.centerXAnchor.constraint(equalTo: glyphContainer.centerXAnchor),
                symbolView.centerYAnchor.constraint(equalTo: glyphContainer.centerYAnchor),
            ])
        } else {
            calendarGlyph.translatesAutoresizingMaskIntoConstraints = false
            glyphContainer.addSubview(calendarGlyph)
            NSLayoutConstraint.activate([
                calendarGlyph.centerXAnchor.constraint(equalTo: glyphContainer.centerXAnchor),
                calendarGlyph.centerYAnchor.constraint(equalTo: glyphContainer.centerYAnchor),
            ])
        }

        titleField.stringValue = smartList.titleText
        titleField.font = RemindersFont.rounded(size: 13, weight: .semibold)
        titleField.textColor = .white
        titleField.lineBreakMode = .byTruncatingTail
        titleField.maximumNumberOfLines = 1
        titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleField)

        countField.font = RemindersFont.rounded(size: 18, weight: .bold, monospacedDigits: true)
        countField.textColor = .white
        countField.alignment = .right
        countField.maximumNumberOfLines = 1
        countField.isHidden = !smartList.showsCount
        countField.setContentHuggingPriority(.required, for: .horizontal)
        countField.setContentCompressionResistancePriority(.required, for: .horizontal)
        countField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(countField)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.tileHeight),
            glyphContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
            glyphContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            glyphContainer.widthAnchor.constraint(equalToConstant: 20),
            glyphContainer.heightAnchor.constraint(equalToConstant: 18),

            titleField.leadingAnchor.constraint(equalTo: glyphContainer.trailingAnchor, constant: 8),
            titleField.centerYAnchor.constraint(equalTo: centerYAnchor),

            countField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            countField.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleField.trailingAnchor.constraint(lessThanOrEqualTo: countField.leadingAnchor, constant: -8),
        ])
    }

    func update(count: Int, isSelected: Bool, day: Int) {
        let changed = self.count != count || self.isSelectedTile != isSelected || self.day != day
        self.count = count
        self.isSelectedTile = isSelected
        self.day = day
        if smartList.showsCount {
            countField.stringValue = String(count)
        }
        if smartList == .today {
            calendarGlyph.day = day
        }
        if changed {
            applyAppearance()
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds

        let innerRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        innerRimLayer.frame = bounds
        innerRimLayer.path = CGPath(
            roundedRect: innerRect,
            cornerWidth: Self.cornerRadius - 0.5,
            cornerHeight: Self.cornerRadius - 0.5,
            transform: nil
        )

        let ringRect = bounds.insetBy(dx: -3, dy: -3)
        selectionRingLayer.frame = bounds
        selectionRingLayer.path = CGPath(
            roundedRect: ringRect,
            cornerWidth: Self.cornerRadius + 3,
            cornerHeight: Self.cornerRadius + 3,
            transform: nil
        )
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers.removeAll()
        if let window {
            let center = NotificationCenter.default
            windowObservers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                self?.applyAppearance()
            })
            windowObservers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                self?.applyAppearance()
            })
        }
        applyAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyAppearance()
    }

    private func applyAppearance() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let isActive = window?.isKeyWindow ?? true
        effectiveAppearance.performAsCurrentDrawingAppearance {
            var (top, bottom) = smartList.tileGradient(isDark: isDark, isActive: isActive)
            if isPressed {
                top = top.blended(withFraction: 0.12, of: .black) ?? top
                bottom = bottom.blended(withFraction: 0.12, of: .black) ?? bottom
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backgroundLayer.colors = [top.cgColor, bottom.cgColor]
            innerRimLayer.strokeColor = NSColor.white.withAlphaComponent(isDark ? 0.07 : 0.22).cgColor
            selectionRingLayer.isHidden = !isSelectedTile
            selectionRingLayer.strokeColor = (isDark
                ? NSColor.white.withAlphaComponent(isActive ? 0.28 : 0.18)
                : NSColor.black.withAlphaComponent(isActive ? 0.15 : 0.10)
            ).cgColor
            CATransaction.commit()
        }
    }

    // MARK: Mouse interaction

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        applyAppearance()
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let inside = bounds.contains(point)
        if inside != isPressed {
            isPressed = inside
            applyAppearance()
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let shouldFire = isPressed && bounds.contains(point)
        isPressed = false
        applyAppearance()
        if shouldFire {
            onSelect()
        }
    }

    // MARK: Accessibility

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }

    override func accessibilityLabel() -> String? {
        smartList.showsCount
            ? String(localized: "\(smartList.titleText), \(count) reminders")
            : smartList.titleText
    }

    override func accessibilityValue() -> Any? {
        isSelectedTile ? 1 : 0
    }

    override func isAccessibilitySelected() -> Bool {
        isSelectedTile
    }

    override func accessibilityPerformPress() -> Bool {
        onSelect()
        return true
    }
}

/// A crisp 18×17 pt calendar page with the current day number, matching the system Today glyph.
final class CalendarDayGlyphView: NSView {
    var day: Int = 1 {
        didSet {
            if day != oldValue { needsDisplay = true }
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 18, height: 17) }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.75, dy: 0.75)
        let path = NSBezierPath(roundedRect: rect, xRadius: 3.5, yRadius: 3.5)
        path.lineWidth = 1.5
        NSColor.white.setStroke()
        path.stroke()

        // Top bar of the calendar page (non-flipped coordinates: near maxY).
        let barY = rect.maxY - 4.0
        let bar = NSBezierPath()
        bar.move(to: NSPoint(x: rect.minX, y: barY))
        bar.line(to: NSPoint(x: rect.maxX, y: barY))
        bar.lineWidth = 1.5
        bar.stroke()

        let text = String(day) as NSString
        let font = RemindersFont.rounded(size: 8.5, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let size = text.size(withAttributes: attrs)
        let bodyRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: barY - rect.minY)
        let origin = NSPoint(
            x: bodyRect.midX - size.width / 2,
            y: bodyRect.midY - size.height / 2 + 0.5
        )
        text.draw(at: origin, withAttributes: attrs)
    }
}
