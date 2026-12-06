import AppKit
import SwiftUI

/// The settings backdrop's two folds, easing between their shapes every five seconds and back.
/// Core Animation runs the morph in the render server, so a settings page showing previews
/// costs the main thread nothing while it waits.
struct SettingsPreviewFolds: NSViewRepresentable {
    let animates: Bool

    func makeNSView(context: Context) -> SettingsPreviewFoldsView { SettingsPreviewFoldsView() }

    func updateNSView(_ view: SettingsPreviewFoldsView, context: Context) { view.animates = animates }
}

final class SettingsPreviewFoldsView: NSView {
    var animates = true {
        didSet { if animates != oldValue { needsLayout = true } }
    }

    /// Holds every layer with a top-left origin, like the SwiftUI drawing this replaces.
    private let canvas = CALayer()
    /// The fold behind, turned over and enlarged: its fill and outline.
    private let back = CALayer()
    private let backFill = CAGradientLayer()
    private let backShape = CAShapeLayer()
    private let backStroke = CAShapeLayer()
    /// The fold in front: two shadows under a gradient fill and a gradient outline.
    private let shade = CALayer()
    private let glow = CALayer()
    private let frontFill = CAGradientLayer()
    private let frontShape = CAShapeLayer()
    private let frontStroke = CAGradientLayer()
    private let frontStrokeShape = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        backFill.colors = [Self.color(0xA6BFFF), Self.color(0x8170CB, alpha: 0.4)]
        backFill.mask = backShape
        backStroke.fillColor = nil
        backStroke.strokeColor = NSColor.white.withAlphaComponent(0.55).cgColor
        backStroke.lineWidth = 0.8
        back.addSublayer(backFill)
        back.addSublayer(backStroke)
        glow.shadowColor = NSColor.white.cgColor
        glow.shadowOpacity = 0.55
        glow.shadowRadius = 5
        shade.shadowColor = Self.color(0x303E91)
        shade.shadowOpacity = 0.32
        shade.shadowRadius = 9
        frontFill.colors = [Self.color(0xF4EAFF), Self.color(0x95D9FC), Self.color(0x7180CB)]
        frontFill.locations = [0, 0.42, 1]
        frontFill.mask = frontShape
        frontStroke.colors = [NSColor.white.withAlphaComponent(0.95).cgColor, NSColor.white.withAlphaComponent(0.3).cgColor,
                              Self.color(0xD5F6FF, alpha: 0.8)]
        frontStrokeShape.fillColor = nil
        frontStrokeShape.strokeColor = NSColor.black.cgColor
        frontStrokeShape.lineWidth = 1
        frontStroke.mask = frontStrokeShape
        for sublayer in [back, shade, glow, frontFill, frontStroke] { canvas.addSublayer(sublayer) }
        layer?.addSublayer(canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Decoration only; the preview's own controls take every click and hover.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let bounds = self.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = window?.backingScaleFactor ?? 2
        for sublayer in [canvas, back, backFill, backShape, backStroke, shade, glow, frontFill, frontShape, frontStroke, frontStrokeShape] {
            sublayer.frame = bounds
            sublayer.contentsScale = scale
        }
        // Mirrored top to bottom about the centre: paths, gradients, offsets and shadows then use
        // the same numbers as the SwiftUI drawing this replaces, whose origin is the top left.
        canvas.sublayerTransform = CATransform3DMakeScale(1, -1, 1)
        // SwiftUI's top-leading to bottom-trailing gradient has bands square to the diagonal in
        // points; Core Animation works in the unit square, so the end point carries the aspect.
        let w2 = bounds.width * bounds.width, h2 = bounds.height * bounds.height
        let reach = (w2 + h2) / (w2 * w2 + h2 * h2)
        for gradient in [backFill, frontFill, frontStroke] {
            gradient.startPoint = .zero
            gradient.endPoint = CGPoint(x: w2 * reach, y: h2 * reach)
        }
        // Turned over and enlarged about the centre, then moved right and up.
        back.transform = CATransform3DConcat(
            CATransform3DConcat(CATransform3DMakeRotation(.pi, 0, 0, 1), CATransform3DMakeScale(1.5, 1.5, 1)),
            CATransform3DMakeTranslation(bounds.width * 0.12, -bounds.height * 0.2, 0))
        glow.shadowOffset = CGSize(width: 0, height: -3)
        shade.shadowOffset = CGSize(width: 0, height: 8)
        // The behind fold runs from the second shape to the first while the front one runs back.
        let first = Self.fold(0, in: bounds), second = Self.fold(1, in: bounds)
        let start = CACurrentMediaTime()
        set(backShape, "path", from: second, to: first, start: start)
        set(backStroke, "path", from: second, to: first, start: start)
        for shape in [frontShape, frontStrokeShape] { set(shape, "path", from: first, to: second, start: start) }
        for shadow in [glow, shade] { set(shadow, "shadowPath", from: first, to: second, start: start) }
        CATransaction.commit()
    }

    /// Five seconds each way with ease at both ends, forever; one shape when motion is reduced.
    private func set(_ target: CALayer, _ keyPath: String, from: CGPath, to: CGPath, start: CFTimeInterval) {
        target.setValue(from, forKeyPath: keyPath)
        target.removeAnimation(forKey: keyPath)
        guard animates else { return }
        let morph = CABasicAnimation(keyPath: keyPath)
        morph.fromValue = from
        morph.toValue = to
        morph.duration = 5
        morph.autoreverses = true
        morph.repeatCount = .infinity
        morph.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        morph.beginTime = start
        morph.isRemovedOnCompletion = false
        target.add(morph, forKey: keyPath)
    }

    private static func fold(_ phase: Double, in rect: CGRect) -> CGPath {
        SettingsPreviewFold(phase: phase).path(in: rect).cgPath
    }

    private static func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}
