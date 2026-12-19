import AppKit

/// Light and dark colors for the native tray's frosted backdrop.
@MainActor struct MenuBarTrayPaint {
    nonisolated static let cornerRadius: CGFloat = 23
    let dark: Bool
    /// 0 is the clearest blur; 1 is a solid surface.
    let frost: Double
    /// Without a frost the paint uses the theme's current one.
    init(dark: Bool, frost: Double? = nil) {
        self.dark = dark
        self.frost = frost ?? MenuBarTrayStyle.current(dark: dark).frost
    }
    let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    let opaque = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    /// Full frost and the accessibility display options replace the blur with a solid surface.
    var solid: Bool { frost >= 1 || opaque || strong }
    /// How much surface color covers the blur. It grows with the square of the frost, so the lower half of
    /// the slider stays clear glass and the upper half frosts over.
    var tint: CGFloat { solid ? 1 : CGFloat((dark ? 0.16 : 0.05) + (dark ? 0.6 : 0.55) * frost * frost) }
    /// How much of the system blur shows; the rest lets the unblurred background through, like clear glass.
    var blur: CGFloat { solid ? 1 : CGFloat(0.3 + 0.7 * frost * frost) }
    var surface: NSColor { color(dark ? 0x272a30 : 0xf6f7fa) }
    var ink: NSColor { color(dark ? 0xf2f4f8 : 0x202631) }
    var secondary: NSColor { strong ? ink : color(dark ? 0xc4cbd6 : 0x515e70) }
    var accent: NSColor { color(dark ? 0xc2d0e7 : 0x2868ca) }
    var highlight: NSColor { color(dark ? 0xeef5ff : 0xb5d2ff) }
    private func color(_ rgb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

/// The tray's backdrop and selected-row paint; decorative views never take mouse hits. The backdrop is a
/// system blur under the tray's tint, edge and shadow, all cut to `outline`. The live tray keeps the
/// rounded rectangle; the genie animation uses another of these views with the bent outline, so the two
/// are the same material in every frame. Unlike Liquid Glass, the blur can take any shape.
@MainActor final class MenuBarTraySkinView: NSView {
    static let shadowOutset: CGFloat = 32
    /// The shadow's blur fades out over about twice its radius, so drop + 2 × radius stays inside the
    /// panel's margin; a longer shadow would be cut in a straight line at the window's edge.
    static let shadowRadius: CGFloat = 11
    static let shadowDrop: CGFloat = 5
    private let isRow: Bool
    private let blur = NSVisualEffectView()
    /// Below the blur: a shadow drawn only outside the outline, so it never darkens the tray itself.
    private let shadowHost = NSView()
    private let dropShadow = CALayer()
    private let shadowCut = CAShapeLayer()
    /// Above the blur: the tint, a sheen from the top and a lit rim, like the edge of a pane of glass.
    private let surfaceHost = NSView()
    private let surface = CAShapeLayer()
    private let sheen = CAGradientLayer()
    private let sheenCut = CAShapeLayer()
    private let rim = CAGradientLayer()
    private let rimCut = CAShapeLayer()
    private var paint: MenuBarTrayPaint?
    /// The backdrop's shape in this view's bounds, y up. Nil is the tray's rounded rectangle, drawn by the
    /// same function as the genie's outline so the two meet exactly when the animation ends.
    var outline: CGPath? { didSet { applyOutline() } }
    /// Where the shadow may draw, in this view's coordinates.
    var shadowArea: CGRect { isRow ? .zero : dropShadow.frame }
    var isPlainSurface: Bool { !isRow && blur.isHidden && paint?.strong == false }
    /// What a backdrop shows, for checking that the tray and its animation agree.
    struct Material: Equatable {
        let dark: Bool, blurred: Bool, blur: CGFloat, tint: CGColor?, edge: CGColor?, edgeWidth: CGFloat, shadow: Float
        /// Whether the lit rim shows and the shadow is hollowed out under the tray.
        let rim: Bool, cutsShadow: Bool
    }
    var material: Material? {
        guard !isRow, let paint else { return nil }
        return Material(dark: paint.dark, blurred: !blur.isHidden, blur: blur.alphaValue, tint: surface.fillColor, edge: surface.strokeColor,
                        edgeWidth: surface.lineWidth, shadow: dropShadow.shadowOpacity,
                        rim: !rim.isHidden, cutsShadow: dropShadow.mask != nil)
    }
    private var selected = false
    private var hovered = false
    /// How a row answers an item dragged over it from the menu bar.
    enum DropMark { case none, accept, refuse }
    var dropMark = DropMark.none { didSet { if dropMark != oldValue { needsDisplay = true } } }

    init(row: Bool = false) {
        isRow = row
        super.init(frame: .zero)
        wantsLayer = true; clipsToBounds = false
        if !row {
            blur.material = .menu; blur.blendingMode = .behindWindow; blur.state = .active
            for host in [shadowHost, surfaceHost] { host.wantsLayer = true }
            dropShadow.shadowColor = NSColor.black.cgColor; dropShadow.shadowRadius = Self.shadowRadius
            dropShadow.shadowOffset = CGSize(width: 0, height: -Self.shadowDrop)
            shadowCut.fillRule = .evenOdd
            shadowHost.layer?.addSublayer(dropShadow)
            surfaceHost.layer?.addSublayer(surface)
            // Host layers are y up: the sheen and the rim's brightest part sit at the top.
            sheen.startPoint = CGPoint(x: 0.5, y: 1); sheen.endPoint = CGPoint(x: 0.5, y: 0)
            sheen.locations = [0, 0.45]; sheen.mask = sheenCut
            rim.startPoint = CGPoint(x: 0.5, y: 1); rim.endPoint = CGPoint(x: 0.5, y: 0)
            rim.locations = [0, 0.55, 1]; rim.mask = rimCut
            rimCut.fillColor = nil; rimCut.strokeColor = NSColor.black.cgColor; rimCut.lineWidth = 1.2
            surfaceHost.layer?.addSublayer(sheen); surfaceHost.layer?.addSublayer(rim)
            for view in [shadowHost, blur, surfaceHost] { addSubview(view) }
        }
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(_ paint: MenuBarTrayPaint, selected: Bool = false, hovered: Bool = false) {
        self.paint = paint; self.selected = selected; self.hovered = hovered
        if !isRow {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            blur.isHidden = paint.solid
            blur.alphaValue = paint.blur
            surface.fillColor = paint.surface.withAlphaComponent(paint.tint).cgColor
            surface.strokeColor = paint.strong ? paint.ink.cgColor : nil
            surface.lineWidth = paint.strong ? 1.5 : 0
            let white = { (alpha: CGFloat) in NSColor.white.withAlphaComponent(alpha).cgColor }
            sheen.colors = [white(paint.dark ? 0.10 : 0.30), white(0)]
            sheen.isHidden = paint.solid
            rim.colors = paint.dark ? [white(0.38), white(0.08), white(0.16)] : [white(0.9), white(0.3), white(0.5)]
            // A solid tray covers its own shadow, so nothing is drawn along its edge: an antialiased cut
            // or a rim there would show as a light line between the tray and its shadow.
            rim.isHidden = paint.solid
            dropShadow.mask = paint.solid ? nil : shadowCut
            dropShadow.shadowOpacity = paint.dark ? 0.45 : 0.22
            CATransaction.commit()
        }
        needsLayout = true; needsDisplay = true
    }
    override func layout() { super.layout(); fitBounds() }
    override func resizeSubviews(withOldSize oldSize: NSSize) { super.resizeSubviews(withOldSize: oldSize); fitBounds() }
    private func fitBounds() {
        guard !isRow else { return }
        for view in [shadowHost, blur, surfaceHost] { view.frame = bounds }
        applyOutline()
    }

    /// Cuts the blur, tint, edge and shadow to the outline in one transaction.
    private func applyOutline() {
        guard !isRow else { return }
        let path = outline ?? MenuBarTrayGenie.shape(progress: 1, target: bounds, source: .zero)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for layer in [surface, sheen, sheenCut, rim, rimCut] { layer.frame = bounds }
        surface.path = path; sheenCut.path = path; rimCut.path = path
        // A mask hides everything outside its own frame, so the shadow layer and its cut reach past the
        // backdrop by the panel's whole margin; otherwise the shadow would stop at the tray's edge.
        let reach = Self.shadowOutset
        dropShadow.frame = bounds.insetBy(dx: -reach, dy: -reach)
        var shift = CGAffineTransform(translationX: reach, y: reach)
        let shifted = path.copy(using: &shift) ?? path
        dropShadow.shadowPath = shifted
        shadowCut.frame = dropShadow.bounds
        let outside = CGMutablePath()
        outside.addRect(dropShadow.bounds)
        outside.addPath(shifted)
        shadowCut.path = outside
        blur.maskImage = bounds.isEmpty ? nil : NSImage(size: bounds.size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(path); context.setFillColor(.black); context.fillPath()
            return true
        }
        CATransaction.commit()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isRow, let paint else { return }
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 13, yRadius: 13)
        if selected {
            paint.accent.withAlphaComponent(paint.strong ? 0.25 : paint.dark ? 0.11 : 0.10).setFill(); shape.fill()
            if !paint.strong {
                gradient(.white.withAlphaComponent(paint.dark ? 0.12 : 0.40),
                         .white.withAlphaComponent(paint.dark ? 0.016 : 0.04), in: shape)
            }
            paint.accent.withAlphaComponent(paint.strong ? 1 : paint.dark ? 0.50 : 0.44).setStroke()
            shape.lineWidth = paint.strong ? 1.5 : 0.75; shape.stroke()
            let marker = NSBezierPath(roundedRect: CGRect(x: 0.5, y: (bounds.height - 26) / 2, width: 3, height: 26),
                                     xRadius: 1, yRadius: 1)
            if paint.strong || paint.opaque { paint.accent.setFill(); marker.fill() }
            else {
                gradient(paint.highlight.withAlphaComponent(0.82), paint.accent.withAlphaComponent(0.78), in: marker)
                NSColor.white.withAlphaComponent(0.72).setFill()
                CGRect(x: 0.5, y: (bounds.height - 26) / 2, width: 0.5, height: 26).fill()
            }
        } else if hovered {
            NSColor.white.withAlphaComponent(paint.dark ? 0.07 : 0.30).setFill(); shape.fill()
        }
        switch dropMark {
        case .none: break
        case .accept:
            paint.accent.withAlphaComponent(paint.dark ? 0.16 : 0.12).setFill(); shape.fill()
            paint.accent.setStroke(); shape.lineWidth = 2; shape.stroke()
        case .refuse:
            paint.secondary.withAlphaComponent(0.7).setStroke()
            shape.lineWidth = 1.5; shape.setLineDash([4, 3], count: 2, phase: 0); shape.stroke()
        }
    }
    private func gradient(_ top: NSColor, _ bottom: NSColor, in shape: NSBezierPath) {
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        shape.addClip()
        NSGradient(starting: top, ending: bottom)?.draw(from: CGPoint(x: 0, y: shape.bounds.minY),
            to: CGPoint(x: 0, y: shape.bounds.maxY), options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    }
}
