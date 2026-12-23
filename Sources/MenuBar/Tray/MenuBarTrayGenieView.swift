import AppKit
import QuartzCore

/// Draws the genie inside the tray's own window, over the hidden live tray. Its backdrop is another
/// `MenuBarTraySkinView` with the live tray's paint, cut every frame to the bent outline, so the tray bends
/// and folds into the icon as one piece; nothing is drawn outside the shape. The backdrop spans only the
/// outline's bounds, because its blur samples what lies behind that whole frame: at progress 1 it has the
/// live tray's frame and outline, so the swap back is one window update with nothing changing.
@MainActor final class MenuBarTrayGenieView: NSView {
    /// The tray's content without its backdrop, and the live paint.
    struct Snapshot { let content: CGImage; let paint: MenuBarTrayPaint }
    private var strips: [CALayer] = []
    let backdrop = MenuBarTraySkinView()
    private let contentHost = NSView()
    private(set) var trayFrame = CGRect.zero
    var rows: Int { strips.count }
    var hasSnapshot: Bool { !strips.isEmpty }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Fading the whole drawing at once keeps the glass and strips in step.
        layer?.allowsGroupOpacity = true
        isHidden = true
        setAccessibilityElement(false)
        contentHost.wantsLayer = true
        contentHost.autoresizingMask = [.width, .height]
        addSubview(backdrop); addSubview(contentHost)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Splits the snapshot into strips for `tray`, in this view's coordinates.
    func load(_ snapshot: Snapshot, tray: CGRect) {
        removeStrips()
        trayFrame = tray
        let rows = MenuBarTrayGenie.rows(forHeight: tray.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentHost.frame = bounds
        backdrop.frame = tray
        backdrop.outline = nil
        appearance = NSAppearance(named: snapshot.paint.dark ? .darkAqua : .aqua)
        backdrop.update(snapshot.paint, fixedSize: tray.size)
        // Strips meet edge to edge so translucent content is never drawn twice.
        strips = (0..<rows).map { Self.strip(snapshot.content, row: $0, of: rows, tray: tray) }
        strips.forEach { contentHost.layer?.addSublayer($0) }
        CATransaction.commit()
    }

    private static func strip(_ image: CGImage, row: Int, of rows: Int, tray: CGRect) -> CALayer {
        let layer = CALayer()
        layer.anchorPoint = .zero
        layer.position = .zero
        let span = 1 / CGFloat(rows)
        layer.bounds = CGRect(x: 0, y: 0, width: tray.width, height: tray.height * span)
        layer.contents = image
        // Crop coordinates start at the bottom of the upright image; row 0 is the top strip.
        layer.contentsRect = CGRect(x: 0, y: 1 - CGFloat(row) / CGFloat(rows) - span, width: 1, height: span)
        layer.minificationFilter = .trilinear
        // Shared horizontal edges stay hard so neighbouring strips meet without hairline seams.
        layer.edgeAntialiasingMask = [.layerLeftEdge, .layerRightEdge]
        layer.allowsEdgeAntialiasing = true
        layer.isHidden = true
        return layer
    }

    /// Bends the content strips and the backdrop to `progress` and fades the whole drawing.
    func show(progress: Double, from source: CGPoint, opacity: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let edges = MenuBarTrayGenie.outline(progress: progress, target: trayFrame, source: source, rows: rows)
        for (layer, quad) in zip(strips, MenuBarTrayGenie.quads(edges)) {
            let transform = MenuBarTrayGenie.transform(from: layer.bounds.size, to: quad)
            if let transform { layer.transform = transform }
            layer.isHidden = transform == nil
        }
        if progress >= 1 {
            backdrop.frame = trayFrame
            backdrop.outline = nil
        } else {
            let shape = MenuBarTrayGenie.shape(progress: progress, target: trayFrame, source: source)
            let box = shape.boundingBoxOfPath
            var origin = CGAffineTransform(translationX: -box.minX, y: -box.minY)
            backdrop.frame = box
            backdrop.outline = shape.copy(using: &origin)
        }
        layer?.opacity = Float(opacity)
        isHidden = false
        CATransaction.commit()
    }

    /// Hides the drawing and releases the snapshot.
    func clear() {
        removeStrips()
        isHidden = true
    }

    private func removeStrips() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strips.forEach { $0.removeFromSuperlayer() }
        CATransaction.commit()
        strips = []
    }

    /// Captures `view` as drawn.
    static func snapshot(of view: NSView, paint: MenuBarTrayPaint) -> Snapshot? {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let content = bitmap.cgImage else { return nil }
        return Snapshot(content: content, paint: paint)
    }
}
