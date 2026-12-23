import AppKit

/// The tray, its opening animation and the sidebar reuse the most recent finishes.
private actor FinishCache {
    static let shared = FinishCache()
    private var recent: [(PanelFinish, PanelFinish.Images)] = []

    func images(for finish: PanelFinish) -> PanelFinish.Images? {
        if let index = recent.firstIndex(where: { $0.0 == finish }) {
            let hit = recent.remove(at: index)
            recent.append(hit)
            return hit.1
        }
        guard !Task.isCancelled, let images = finish.render() else { return nil }
        recent.append((finish, images))
        while recent.reduce(0, { $0 + $1.1.bytes }) > 20 * 1024 * 1024 { recent.removeFirst() }
        return images
    }
}

@MainActor final class PanelFinishView: NSView {
    private let base = CALayer()
    private let reflection = CALayer()
    private var tracking: NSTrackingArea?
    private struct Configuration {
        let panel: PanelAppearance
        let tuning: PanelTuning
        let radius: CGFloat
        let size: CGSize?
    }
    private var configuration: Configuration?
    private var pending: Task<Void, Never>?
    private var requested: PanelFinish?
    private var followsPointer = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        base.contentsScale = 2
        reflection.contentsScale = 2
        reflection.opacity = 0.5
        layer?.addSublayer(base)
        layer?.addSublayer(reflection)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }
    deinit { pending?.cancel() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The genie scales a single pair of images through all intermediate frames.
    func configure(_ panel: PanelAppearance, tuning: PanelTuning, radius: CGFloat, fixedSize: CGSize? = nil) {
        configuration = Configuration(panel: panel, tuning: tuning, radius: radius, size: fixedSize)
        followsPointer = panel.material.usesFinish && tuning.motion && fixedSize == nil
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !followsPointer { tilt(0.5, animated: false) }
        updateFinish()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        reflection.frame = bounds
        CATransaction.commit()
        updateFinish()
    }

    private func updateFinish() {
        guard let configuration, !isHidden else { return }
        let size = configuration.size ?? bounds.size
        guard size.width >= 2, size.height >= 2 else { return }
        let finish = PanelFinish(configuration.panel, tuning: configuration.tuning,
                                 size: size, radius: configuration.radius)
        guard finish != requested else { return }
        pending?.cancel()
        if requested?.appearance != finish.appearance { display(nil) }
        requested = finish
        guard finish.appearance.material.usesFinish else { return }
        pending = Task { [weak self] in
            let images = await FinishCache.shared.images(for: finish)
            guard !Task.isCancelled, let self else { return }
            display(images)
        }
    }

    private func display(_ images: PanelFinish.Images?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.contents = images?.left
        reflection.contents = images?.right
        // Keep the rendered corners at their point size while a new texture is pending.
        var center = CGRect(x: 0, y: 0, width: 1, height: 1)
        if let images, let configuration, configuration.size == nil {
            let limit = CGFloat(min(images.left.width, images.left.height) - 1) / 2
            let cap = min(configuration.radius * base.contentsScale, limit)
            center = center.insetBy(dx: cap / CGFloat(images.left.width), dy: cap / CGFloat(images.left.height))
        }
        base.contentsCenter = center
        reflection.contentsCenter = center
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseMoved,
                                                       .mouseEnteredAndExited], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseMoved(with event: NSEvent) {
        guard followsPointer, !bounds.isEmpty else { return }
        let point = convert(event.locationInWindow, from: nil)
        let fraction = point.x / bounds.width * 0.8 + (1 - point.y / bounds.height) * 0.2
        tilt(Float(min(1, max(0, fraction))), animated: true)
    }

    override func mouseExited(with event: NSEvent) { tilt(0.5, animated: followsPointer) }

    private func tilt(_ amount: Float, animated: Bool) {
        let previous = reflection.presentation()?.opacity ?? reflection.opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        reflection.opacity = amount
        reflection.removeAnimation(forKey: "tilt")
        if animated && previous != amount {
            let transition = CABasicAnimation(keyPath: "opacity")
            transition.fromValue = previous
            transition.toValue = amount
            transition.duration = 0.35
            transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
            reflection.add(transition, forKey: "tilt")
        }
        CATransaction.commit()
    }
}
