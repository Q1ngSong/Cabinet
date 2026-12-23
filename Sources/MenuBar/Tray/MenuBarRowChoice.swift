import AppKit

@MainActor final class MenuBarRowChoice: NSView {
    let strip = MenuBarTrayView(frame: .zero)
    let empty = NSTextField(labelWithString: L10n.text("tray.rows.empty"))
    private let name = NSTextField(labelWithString: "")
    private let appName = NSTextField(labelWithString: "")
    private let number: NSTextField
    private let check = NSImageView()
    private let background = MenuBarTraySkinView(row: true)
    private var paint: MenuBarTrayPaint?
    private var tracking: NSTrackingArea?
    private var hovered = false { didSet { updatePaint() } }
    var dropMark = MenuBarTraySkinView.DropMark.none { didSet { if dropMark != oldValue { updatePaint() } } }
    var onPress: (() -> Void)?
    var rowTitle = "" {
        didSet {
            guard rowTitle != oldValue else { return }
            setAccessibilityLabel(rowTitle)
            name.stringValue = rowTitle
            needsLayout = true
        }
    }
    var hoverName: String? {
        didSet {
            appName.stringValue = hoverName ?? ""
            appName.isHidden = appName.stringValue.isEmpty
        }
    }
    private(set) var selected = false
    override var isFlipped: Bool { true }

    init(row: Int) {
        number = NSTextField(labelWithString: "\(row + 1)")
        super.init(frame: .zero)
        addSubview(background)
        number.alignment = .center
        empty.font = .systemFont(ofSize: 11)
        name.lineBreakMode = .byTruncatingTail
        name.maximumNumberOfLines = 1
        appName.isHidden = true
        appName.alignment = .right
        appName.font = .systemFont(ofSize: 11, weight: .medium)
        appName.lineBreakMode = .byTruncatingTail
        appName.maximumNumberOfLines = 1
        appName.setAccessibilityElement(false)
        check.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .bold))
        check.setAccessibilityElement(false)
        [number, strip, empty, name, appName, check].forEach(addSubview)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }

    func apply(_ paint: MenuBarTrayPaint, selected: Bool) {
        guard self.paint != paint || self.selected != selected else { return }
        self.paint = paint
        self.selected = selected
        setAccessibilityValue(selected ? 1 : 0)
        updatePaint()
    }

    private func updatePaint() {
        guard let paint else { return }
        let left = paint.tuning.numberOnLeft
        background.update(paint, hovered: hovered && !selected)
        background.dropMark = dropMark
        number.font = .monospacedDigitSystemFont(ofSize: left ? 13 : 11, weight: selected ? .semibold : .medium)
        number.textColor = selected && left ? paint.accent : paint.secondary
        empty.textColor = paint.secondary
        appName.textColor = paint.secondary
        name.font = .systemFont(ofSize: 12, weight: selected ? .semibold : .medium)
        name.textColor = selected && paint.appearance.porcelain ? paint.appearance.color(0x923913, 0xffba89) : paint.ink
        check.isHidden = left || !selected
        check.contentTintColor = paint.accent
        strip.ink = paint.ink
        needsDisplay = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        background.frame = bounds
        let left = paint?.tuning.numberOnLeft != false
        let textX: CGFloat = left ? 54 : 18
        let inset: CGFloat = left ? 42 : 7
        number.frame = left ? CGRect(x: 10, y: 25, width: 23, height: 18)
            : CGRect(x: bounds.width - 42, y: 7, width: 21, height: 17)
        // Reserve room for both labels so hovering never moves the row title or checkmark.
        let trailing = left ? bounds.width - 16 : number.frame.minX - 9
        let gap: CGFloat = 10
        let titleLimit = max(0, trailing - textX - (left ? 0 : 17) - gap - 76)
        let titleWidth = min(titleLimit, ceil(name.attributedStringValue.size().width) + 8)
        name.frame = CGRect(x: textX, y: 6, width: titleWidth, height: 18)
        check.frame = CGRect(x: name.frame.maxX + 4, y: 8, width: 13, height: 13)
        let start = (check.isHidden ? name.frame.maxX : check.frame.maxX) + gap
        appName.frame = CGRect(x: start, y: 7, width: max(0, trailing - start), height: 17)
        strip.frame = CGRect(x: inset, y: 24, width: max(0, bounds.width - inset - 8), height: 38)
        empty.frame = CGRect(x: textX, y: 34, width: max(0, bounds.width - textX - 16), height: 18)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let paint else { return }
        let rule = paint.ink.withAlphaComponent(paint.strong ? 0.6 : 0.18)
        if paint.tuning.numberOnLeft {
            rule.setFill()
            NSRect(x: 38, y: (bounds.height - 24) / 2, width: 0.5, height: 24).fill()
        } else {
            rule.setStroke()
            let key = NSBezierPath(roundedRect: number.frame.insetBy(dx: 0, dy: -0.5), xRadius: 5, yRadius: 5)
            key.lineWidth = 0.7
            key.stroke()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                  owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }
    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}

/// Keep the keyboard legend aligned to the trailing edge even with hidden, nonconsecutive rows.
@MainActor final class TrayKeyHints: NSView {
    var numbers = "" {
        didSet {
            setAccessibilityValue([numbers, "↑", "↓", "esc"].filter { !$0.isEmpty }.joined(separator: " "))
            setAccessibilityHelp(L10n.text("tray.rows.choose"))
            needsDisplay = true
        }
    }
    var textColor = NSColor.secondaryLabelColor { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        var end = bounds.maxX
        for (title, width) in [("esc", 28), ("↓", 18), ("↑", 18)] {
            let key = CGRect(x: end - CGFloat(width), y: 2.5, width: CGFloat(width), height: 17)
            let outline = NSBezierPath(roundedRect: key, xRadius: 4.5, yRadius: 4.5)
            textColor.withAlphaComponent(0.33).setStroke()
            outline.lineWidth = 0.7
            outline.stroke()
            let size = title.size(withAttributes: style)
            title.draw(at: CGPoint(x: key.midX - size.width / 2, y: key.midY - size.height / 2), withAttributes: style)
            end = key.minX - 5
        }
        let size = numbers.size(withAttributes: style)
        numbers.draw(at: CGPoint(x: end - size.width - 4, y: bounds.midY - size.height / 2), withAttributes: style)
    }
}
