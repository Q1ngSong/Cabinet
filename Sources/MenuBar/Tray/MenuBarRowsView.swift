import AppKit
import QuartzCore

/// Native row layout for macOS 27 artwork and the fixed glass appearance.
@MainActor final class MenuBarRowsView: NSView {
    static let rowHeight: CGFloat = 72
    static let headerHeight: CGFloat = 50
    static let chromeHeight: CGFloat = 94
    static let size = CGSize(width: 348, height: chromeHeight + 3 * rowHeight)
    var preferredSize: CGSize {
        CGSize(width: 348, height: Self.chromeHeight + CGFloat(min(6, choices.count)) * Self.rowHeight + messageHeight)
    }
    private var messageHeight: CGFloat { footer.isHidden ? 0 : 40 }
    private let background = MenuBarTraySkinView()
    private let mark = NSImageView(image: MenuBarIconStyle.drawers.image)
    private let settings = NSButton(image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil) ?? NSImage(),
                                    target: nil, action: nil)
    private let quit = NSButton(image: NSImage(systemSymbolName: "power", accessibilityDescription: nil) ?? NSImage(),
                                target: nil, action: nil)
    private let scroll = NSScrollView()
    private let rows = FlippedRowsView()
    private let selectionBackground = MenuBarTraySkinView(row: true)
    private static let selectionAnimation = "rowSelection"
    private let title = NSTextField(labelWithString: L10n.text("tray.rows.title"))
    private let hint = NSTextField(labelWithString: L10n.text("tray.rows.choose"))
    private let footer = NSTextField(wrappingLabelWithString: "")
    private let reset = NSButton(image: NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: nil) ?? NSImage(),
                                 target: nil, action: nil)
    private var choices: [MenuBarRowChoice] = []
    private var rowIndices: [Int] = []
    /// One fixed line at the top centre while dragging, so the tray never changes size mid-drag.
    private let dragNote = NSTextField(labelWithString: "")
    private var noteGeneration = 0
    /// A long press on any icon jiggles every row; ⊖ removes an icon from its row.
    private(set) var editing = false
    var onSelectRow: ((Int) -> Void)?
    /// A drag of an icon out of a row: the row, the item, its slot on screen, and the gesture.
    var onDragIcon: ((Int, MenuBarItem, CGRect, MenuBarDragGate.Signal) -> Void)?
    /// ⊖ on an icon while editing: the row and the item.
    var onRemoveIcon: ((Int, MenuBarItem) -> Void)?
    var onCycleRow: ((Int) -> Void)?
    var onDismiss: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onResize: (() -> Void)?
    var onReset: (() -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = false
        addSubview(background)
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        mark.contentTintColor = .labelColor
        hint.font = .systemFont(ofSize: 10); hint.textColor = .secondaryLabelColor
        hint.alignment = .right; hint.stringValue = "1–9 · Tab/⇧Tab · Esc"
        hint.toolTip = L10n.text("tray.rows.choose")
        footer.font = .systemFont(ofSize: 10); footer.textColor = .secondaryLabelColor; footer.isHidden = true
        dragNote.font = .systemFont(ofSize: 10, weight: .medium); dragNote.alignment = .center
        dragNote.lineBreakMode = .byTruncatingTail; dragNote.maximumNumberOfLines = 1; dragNote.isHidden = true
        reset.isBordered = false; reset.contentTintColor = .secondaryLabelColor
        reset.font = .systemFont(ofSize: 10); reset.imagePosition = .imageLeading
        reset.imageHugsTitle = true; reset.alignment = .left
        reset.image = reset.image?.withSymbolConfiguration(.init(pointSize: 10, weight: .regular))
        reset.target = self; reset.action = #selector(resetPressed)
        settings.isBordered = false; settings.contentTintColor = .secondaryLabelColor
        settings.toolTip = L10n.text("app.settings"); settings.setAccessibilityLabel(settings.toolTip)
        settings.target = self; settings.action = #selector(settingsPressed)
        quit.isBordered = false; quit.target = self; quit.action = #selector(quitPressed)
        [mark, title, dragNote, hint, footer, reset, settings, quit].forEach(addSubview)
        updateMaterial()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(accessibilityChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        // Preferences can change on any thread; repaint on the main queue.
        styleObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
            object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.preferencesChanged() } }
        scroll.drawsBackground = false; scroll.hasVerticalScroller = false; scroll.borderType = .noBorder
        rows.autoresizingMask = [.width]
        selectionBackground.isHidden = true
        rows.addSubview(selectionBackground)
        scroll.documentView = rows; addSubview(scroll)
        setAccessibilityRole(.group); setAccessibilityLabel(L10n.text("tray.rows.title"))
    }
    required init?(coder: NSCoder) { nil }
    func show(items: [MenuBarItem], configuration: MenuBarRows, current: Int, message: String? = nil) {
        setAccessibilityLabel(L10n.text("tray.rows.title"))
        if rowIndices != configuration.visibleRows {
            finishSelectionAnimation()
            selectionBackground.isHidden = true
            choices.forEach { $0.removeFromSuperview() }
            rowIndices = configuration.visibleRows
            choices = rowIndices.map { row in
                let choice = MenuBarRowChoice(row: row)
                choice.autoresizingMask = [.width]
                choice.onPress = { [weak self] in self?.press(row) }
                choice.strip.onSelect = { [weak self] in self?.press(row) }
                choice.strip.onDrag = { [weak self] in self?.onDragIcon?(row, $0, $1, $2) }
                choice.strip.onLongPress = { [weak self] in self?.setEditing(true) }
                choice.strip.onRemove = { [weak self] in self?.onRemoveIcon?(row, $0) }
                choice.strip.editing = editing
                rows.addSubview(choice)
                return choice
            }
        }

        for (index, choice) in choices.enumerated() {
            let row = rowIndices[index]
            let group = configuration.rows[row].flatMap { key in items.filter { $0.selectionKey == key } }
            choice.strip.show(items: group)
            choice.empty.isHidden = !group.isEmpty
            choice.empty.stringValue = L10n.text(configuration.rows[row].isEmpty
                ? "tray.rows.nativeEmpty" : "tray.rows.offline")
            choice.name.stringValue = configuration.names[row]
            choice.name.isHidden = configuration.names[row].isEmpty
            choice.needsLayout = true
            choice.setAccessibilityLabel(configuration.title(for: row))
            choice.selected = row == current
        }
        reset.toolTip = L10n.text("rows.settings.nativeResetHelp")
        reset.setAccessibilityLabel(reset.toolTip)
        reset.title = L10n.text("tray.rows.showAll")
        let numberedRows = rowIndices.filter { $0 < 9 }.map { $0 + 1 }
        let numbers = numberedRows.count > 1 && numberedRows == Array(1..<(numberedRows.count + 1))
            ? "1–\(numberedRows.count)" : numberedRows.map(String.init).joined(separator: ",")
        hint.stringValue = (numbers.isEmpty ? "" : numbers + " · ") + "Tab/⇧Tab · Esc"
        hint.toolTip = L10n.text("tray.rows.choose")
        updateMaterial()
        title.stringValue = AppIdentity.displayName
        quit.toolTip = L10n.text("app.quit"); quit.setAccessibilityLabel(quit.toolTip)
        settings.toolTip = L10n.text("app.settings"); settings.setAccessibilityLabel(settings.toolTip)
        showMessage(message ?? "")
    }
    func revealSelection() {
        if let choice = choices.first(where: \.selected) { choice.scrollToVisible(choice.bounds) }
    }
    func finishSelectionAnimation() {
        selectionBackground.layer?.removeAnimation(forKey: Self.selectionAnimation)
    }
    /// A single surface follows the latest target from its current onscreen position.
    private func positionSelection() {
        guard let choice = choices.first(where: \.selected) else {
            finishSelectionAnimation()
            selectionBackground.isHidden = true
            return
        }
        let target = choice.frame
        let animate = window?.isVisible == true && !selectionBackground.isHidden
            && selectionBackground.frame.size == target.size
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard selectionBackground.frame != target || selectionBackground.isHidden else { return }
        let layer = selectionBackground.layer
        let start = layer?.presentation()?.position ?? layer?.position
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        finishSelectionAnimation()
        selectionBackground.frame = target
        selectionBackground.isHidden = false
        if animate, let layer, let start, start != layer.position {
            let animation = CABasicAnimation(keyPath: "position")
            animation.fromValue = NSValue(point: start)
            animation.toValue = NSValue(point: layer.position)
            animation.duration = 0.16
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(animation, forKey: Self.selectionAnimation)
        }
        CATransaction.commit()
    }
    /// The row under a screen point, counting only the part of the list scrolled into view.
    func row(atScreen point: NSPoint) -> Int? {
        guard let window else { return nil }
        let visible = window.convertToScreen(scroll.convert(scroll.bounds, to: nil))
        guard visible.contains(point) else { return nil }
        for (index, choice) in choices.enumerated()
        where window.convertToScreen(choice.convert(choice.bounds, to: nil)).contains(point) {
            return rowIndices[index]
        }
        return nil
    }
    /// While editing, a click anywhere but ⊖ finishes instead of choosing a row.
    private func press(_ row: Int) {
        if editing { setEditing(false) } else { onSelectRow?(row) }
    }
    func setEditing(_ on: Bool) {
        guard on != editing else { return }
        editing = on
        choices.forEach { $0.strip.editing = on }
        if dragNote.isHidden || !on { showDrop(row: nil, accepted: false, note: nil) }
    }
    /// Marks the row a dragged icon is over; `note` fills the line at the top centre.
    /// Without one, the line shows how to leave editing, or nothing.
    func showDrop(row: Int?, accepted: Bool, note: String?) {
        for (index, choice) in choices.enumerated() {
            choice.dropMark = rowIndices[index] != row ? .none : accepted ? .accept : .refuse
        }
        noteGeneration += 1
        let line = note ?? (editing ? L10n.text("tray.edit.hint") : nil)
        dragNote.stringValue = line ?? ""
        dragNote.isHidden = line == nil
    }
    /// A note about a drag that already ended, cleared after a moment unless another drag replaced it.
    func flashNote(_ note: String) {
        showDrop(row: nil, accepted: false, note: note)
        let generation = noteGeneration
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, noteGeneration == generation else { return }
            showDrop(row: nil, accepted: false, note: nil)
        }
    }
    /// Fades the icon being dragged out of `row`; nil restores every row.
    func fadeDragSource(row: Int?, id: String?) {
        for (index, choice) in choices.enumerated() { choice.strip.fade(rowIndices[index] == row ? id : nil) }
    }
    /// Routine instructions stay in the tooltip; progress and failures get a readable status area.
    func showMessage(_ text: String) {
        let wasHidden = footer.isHidden
        footer.stringValue = text
        footer.isHidden = text.isEmpty
        toolTip = L10n.text("tray.rows.choose")
        needsLayout = true
        if wasHidden != footer.isHidden { onResize?() }
    }
    /// The genie draws the backdrop with its own skin view and this paint, so only content is captured.
    func animationSnapshot() -> MenuBarTrayGenieView.Snapshot? {
        let paint = paintedPaint ?? MenuBarTrayPaint(dark: currentStyle().dark, frost: currentStyle().frost)
        background.isHidden = true
        defer { background.isHidden = hiddenForAnimation }
        return MenuBarTrayGenieView.snapshot(of: self, paint: paint)
    }

    /// While the genie draws the tray, the live tray, glass included, stays out of sight.
    var hiddenForAnimation = false {
        didSet { alphaValue = hiddenForAnimation ? 0 : 1; background.isHidden = hiddenForAnimation }
    }
    var backdropMaterial: MenuBarTraySkinView.Material? { background.material }

    /// The chosen style and frost last painted, so unrelated preference writes repaint nothing.
    private var paintedStyle: (MenuBarTrayStyle, Double)?
    private var paintedPaint: MenuBarTrayPaint?
    private var styleObserver: NSObjectProtocol?
    /// The theme, through the panel's appearance, decides light or dark glass.
    private func currentStyle() -> MenuBarTrayStyle {
        MenuBarTrayStyle.current(dark: effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
    }
    private func updateMaterial() {
        let style = currentStyle()
        paintedStyle = (style, style.frost)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let paint = MenuBarTrayPaint(dark: style.dark, frost: style.frost)
            paintedPaint = paint
            background.update(paint)
            selectionBackground.update(paint, selected: true)
            title.textColor = paint.ink; mark.contentTintColor = paint.ink
            hint.textColor = paint.secondary; footer.textColor = paint.secondary; dragNote.textColor = paint.secondary
            quit.contentTintColor = paint.secondary
            settings.contentTintColor = paint.secondary; reset.contentTintColor = paint.secondary
            reset.attributedTitle = NSAttributedString(string: reset.title,
                attributes: [.foregroundColor: paint.secondary, .font: reset.font ?? NSFont.systemFont(ofSize: 10)])
            choices.forEach { $0.apply(paint) }
        }
    }
    private func preferencesChanged() {
        let style = currentStyle()
        guard paintedStyle?.0 != style || paintedStyle?.1 != style.frost else { return }
        updateMaterial()
    }
    @objc private func accessibilityChanged() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { finishSelectionAnimation() }
        updateMaterial()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance(); updateMaterial()
    }
    @objc private func quitPressed() { NSApp.terminate(nil) }
    @objc private func settingsPressed() { onOpenSettings?() }
    @objc private func resetPressed() { onReset?() }
    func updateIcon(_ image: CGImage?, name: String, for id: String) {
        choices.forEach { $0.strip.updateIcon(image, name: name, for: id) }
    }
    override func layout() {
        super.layout()
        background.frame = bounds
        mark.frame = CGRect(x: 20, y: 14, width: 22, height: 22)
        title.frame = CGRect(x: 56, y: 15, width: bounds.width - 138, height: 19)
        dragNote.frame = CGRect(x: 100, y: 18, width: max(0, bounds.width - 200), height: 14)
        quit.frame = CGRect(x: bounds.width - 70, y: 13, width: 24, height: 24)
        settings.frame = CGRect(x: bounds.width - 42, y: 13, width: 24, height: 24)
        scroll.frame = CGRect(x: 14, y: Self.headerHeight, width: bounds.width - 28,
                              height: max(0, bounds.height - Self.chromeHeight - messageHeight))
        rows.frame = CGRect(x: 0, y: 0, width: scroll.contentSize.width, height: CGFloat(choices.count) * Self.rowHeight)
        for (row, choice) in choices.enumerated() {
            choice.frame = CGRect(x: 0, y: CGFloat(row) * Self.rowHeight, width: rows.bounds.width, height: Self.rowHeight - 6)
        }
        positionSelection()
        footer.frame = CGRect(x: 18, y: scroll.frame.maxY + 3, width: bounds.width - 36, height: 34)
        reset.frame = CGRect(x: 18, y: bounds.height - 35, width: 110, height: 22)
        hint.frame = CGRect(x: 140, y: bounds.height - 31, width: bounds.width - 160, height: 16)
    }
    override func cancelOperation(_ sender: Any?) { if editing { setEditing(false) } else { onDismiss?() } }
    /// The panel routes these before AppKit can use Tab to focus a footer button.
    @discardableResult func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 53 { if editing { setEditing(false) } else { onDismiss?() }; return true }
        if event.keyCode == 48, modifiers.subtracting(.shift).isEmpty {
            if !event.isARepeat { onCycleRow?(modifiers.contains(.shift) ? -1 : 1) }
            return true
        }
        guard modifiers.isEmpty else { return false }
        if event.keyCode == 125 || event.keyCode == 126 {
            if !event.isARepeat { onCycleRow?(event.keyCode == 125 ? 1 : -1) }
            return true
        }
        if let characters = event.charactersIgnoringModifiers, let row = Int(characters),
           (1...9).contains(row), rowIndices.contains(row - 1) {
            if !event.isARepeat { onSelectRow?(row - 1) }
            return true
        }
        return false
    }
    override func keyDown(with event: NSEvent) {
        if !handleKey(event) { super.keyDown(with: event) }
    }

}

@MainActor private final class MenuBarRowChoice: NSView {
    let strip = MenuBarTrayView(frame: .zero)
    let empty = NSTextField(labelWithString: L10n.text("tray.rows.empty"))
    let name = NSTextField(labelWithString: "")
    private let number: NSTextField
    private let background = MenuBarTraySkinView(row: true)
    private var paint: MenuBarTrayPaint?
    private var tracking: NSTrackingArea?
    private var hovered = false { didSet { updatePaint() } }
    var dropMark = MenuBarTraySkinView.DropMark.none { didSet { if dropMark != oldValue { updatePaint() } } }
    var onPress: (() -> Void)?
    var selected = false {
        didSet {
            updatePaint()
            setAccessibilityValue(selected ? 1 : 0)
        }
    }
    override var isFlipped: Bool { true }
    init(row: Int) {
        number = NSTextField(labelWithString: "\(row + 1)")
        super.init(frame: .zero)
        addSubview(background)
        number.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium); number.alignment = .center
        number.textColor = .secondaryLabelColor
        empty.font = .systemFont(ofSize: 11); empty.textColor = .secondaryLabelColor
        name.font = .systemFont(ofSize: 10, weight: .medium); name.lineBreakMode = .byTruncatingTail
        [number, strip, empty, name].forEach(addSubview)
        setAccessibilityRole(.button); setAccessibilityLabel(L10n.text("tray.rows.number", String(row + 1)))
    }
    required init?(coder: NSCoder) { nil }
    func apply(_ paint: MenuBarTrayPaint) { self.paint = paint; updatePaint() }
    private func updatePaint() {
        guard let paint else { return }
        background.update(paint, hovered: hovered && !selected)
        background.dropMark = dropMark
        number.textColor = selected ? paint.ink : paint.secondary
        empty.textColor = paint.ink
        name.textColor = paint.secondary
        strip.ink = paint.ink
        needsDisplay = true
    }
    override func layout() {
        super.layout()
        background.frame = bounds
        let labelY = (bounds.height - 18) / 2
        number.frame = CGRect(x: 10, y: labelY, width: 22, height: 18)
        name.frame = CGRect(x: 50, y: 3, width: max(0, bounds.width - 62), height: 16)
        strip.frame = CGRect(x: 42, y: name.isHidden ? 5 : 20, width: max(0, bounds.width - 50), height: bounds.height - (name.isHidden ? 10 : 22))
        empty.frame = CGRect(x: 50, y: labelY, width: max(0, bounds.width - 62), height: 18)
    }
    override func draw(_ dirtyRect: NSRect) {
        (paint?.ink ?? .labelColor).withAlphaComponent(0.18).setFill()
        NSRect(x: 39, y: (bounds.height - 26) / 2, width: 0.5, height: 26).fill()
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() } }
    override func accessibilityPerformPress() -> Bool { onPress?(); return true }
}

@MainActor private final class FlippedRowsView: NSView {
    override var isFlipped: Bool { true }
}

/// Transparent space belongs to the shadow, not the tray's layout or click target.
@MainActor final class MenuBarTrayContainerView: NSView {
    let tray: MenuBarRowsView
    /// The open and close animation, drawn in this window so the hand-over to the tray is one update.
    let genie = MenuBarTrayGenieView()
    static let inset = MenuBarTraySkinView.shadowOutset

    static func size(for content: CGSize) -> CGSize {
        CGSize(width: content.width + 2 * inset, height: content.height + 2 * inset)
    }

    init(tray: MenuBarRowsView) {
        self.tray = tray
        super.init(frame: CGRect(origin: .zero, size: Self.size(for: tray.preferredSize)))
        clipsToBounds = false
        tray.frame = bounds.insetBy(dx: Self.inset, dy: Self.inset)
        genie.frame = bounds
        genie.autoresizingMask = [.width, .height]
        addSubview(tray); addSubview(genie)
    }
    required init?(coder: NSCoder) { nil }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        tray.frame = CGRect(x: Self.inset, y: Self.inset,
                            width: max(0, bounds.width - 2 * Self.inset),
                            height: max(0, bounds.height - 2 * Self.inset))
        genie.frame = bounds
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard tray.frame.contains(convert(point, from: superview)) else { return nil }
        return super.hitTest(point)
    }
}
