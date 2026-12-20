import AppKit
import QuartzCore

/// Times tray transitions. Each display frame moves the progress, asks `MenuBarTrayGenie` for the
/// outline and lets the tray window's `MenuBarTrayGenieView` draw it over the hidden live tray. A
/// reversal in either direction continues from the current shape.
@MainActor final class MenuBarTrayAnimation: NSObject {
    enum Effect: String, CaseIterable { case genie, none }
    enum Transition { case opening, closing }
    nonisolated static let defaultDuration = 0.45
    nonisolated static let durationRange = 0.2...1.2

    private weak var tray: MenuBarRowsView?
    private weak var genie: MenuBarTrayGenieView?
    private var link: CADisplayLink?
    private var motion: Motion?
    /// Runs once closing ends, whether it played out, was cut short or had no animation.
    private var onClosed: (() -> Void)?
    /// Where the shape leaves the icon, in the genie view's coordinates, while a transition plays.
    var origin: CGPoint? { motion?.source }

    private struct Motion {
        let transition: Transition
        let started: CFTimeInterval
        let from: Double
        let duration: TimeInterval
        /// Where the shape starts, in the genie view's coordinates.
        let source: CGPoint
        var progress: Double
    }

    /// Call while the tray's panel is ordered in. `source` is where the shape starts, in screen coordinates.
    /// `closed` runs when a closing transition ends; reopening first drops it.
    func run(_ transition: Transition, view: MenuBarRowsView, source: CGPoint, effect: Effect,
             duration: TimeInterval, closed: (() -> Void)? = nil) {
        onClosed = transition == .closing ? closed : nil
        guard effect == .genie, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let genie = (view.superview as? MenuBarTrayContainerView)?.genie, let window = view.window,
              view.bounds.width > 0, view.bounds.height > 0 else { return finish() }
        let target = genie.convert(view.bounds, from: view)
        // A reversal keeps the strips on screen; the hidden live tray is captured only when nothing plays.
        if motion == nil || !genie.hasSnapshot {
            guard let snapshot = view.animationSnapshot() else { return finish() }
            genie.load(snapshot, tray: target)
        }
        let point = genie.convert(window.convertPoint(fromScreen: source), from: nil)
        let start = motion?.progress ?? (transition == .opening ? 0 : 1)
        motion = Motion(transition: transition, started: CACurrentMediaTime(), from: start,
                        duration: min(max(duration, Self.durationRange.lowerBound), Self.durationRange.upperBound),
                        source: point, progress: start)
        tray = view; self.genie = genie
        view.hiddenForAnimation = true
        draw(start)
        if link == nil {
            let link = genie.displayLink(target: self, selector: #selector(step))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    /// Ends either transition: shows the live tray in the same window update that removes the drawing.
    func finish() {
        link?.invalidate(); link = nil
        motion = nil
        let closed = onClosed; onClosed = nil
        closed?()
        tray?.hiddenForAnimation = false
        genie?.clear()
    }

    @objc private func step(_ link: CADisplayLink) {
        guard var motion else { return finish() }
        let elapsed = (CACurrentMediaTime() - motion.started) / motion.duration
        let opening = motion.transition == .opening
        motion.progress = opening ? min(1, motion.from + elapsed) : max(0, motion.from - elapsed)
        self.motion = motion
        if opening ? motion.progress >= 1 : motion.progress <= 0 { return finish() }
        draw(motion.progress)
    }

    private func draw(_ progress: Double) {
        guard let motion, let genie else { return }
        genie.show(progress: progress, from: motion.source, opacity: MenuBarTrayGenie.opacity(at: progress))
    }
}
