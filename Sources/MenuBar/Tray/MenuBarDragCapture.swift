import AppKit
import ApplicationServices

/// Decides each left-button event while the tray is open.
///
/// MenuBarAgent removes an item whose ⌘-drag ends far from the menu bar, and the tray lies outside it.
/// A ⌘-press in a menu bar therefore belongs to Cabinet from press to release: MenuBarAgent never
/// receives it, so no system drag exists that a release over the tray could end.
struct MenuBarDragGate: Equatable, Sendable {
    enum Signal: Equatable, Sendable {
        case began(CGPoint)
        case moved(CGPoint, copy: Bool)
        case ended(CGPoint, copy: Bool)
        case cancelled
    }

    struct Outcome: Equatable, Sendable {
        var consume = false
        /// A plain press already delivered to the menu bar must not turn into a ⌘-drag midway.
        var stripCommand = false
        var signal: Signal?
    }

    private(set) var capturing = false
    private var plainPressInBar = false

    mutating func handle(_ type: CGEventType, at point: CGPoint, command: Bool, option: Bool, inBar: Bool) -> Outcome {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Events may have passed unseen; the gesture cannot be trusted to finish here.
            plainPressInBar = false
            guard capturing else { return Outcome() }
            capturing = false
            return Outcome(signal: .cancelled)
        case .leftMouseDown:
            plainPressInBar = false
            if command && inBar {
                capturing = true
                return Outcome(consume: true, signal: .began(point))
            }
            plainPressInBar = inBar
            // A new press while capturing means the release went somewhere the tap did not see.
            guard capturing else { return Outcome() }
            capturing = false
            return Outcome(signal: .cancelled)
        case .leftMouseDragged:
            if capturing { return Outcome(consume: true, signal: .moved(point, copy: option)) }
            return Outcome(stripCommand: plainPressInBar && command)
        case .leftMouseUp:
            if capturing {
                capturing = false
                return Outcome(consume: true, signal: .ended(point, copy: option))
            }
            defer { plainPressInBar = false }
            return Outcome(stripCommand: plainPressInBar && command)
        default:
            return Outcome()
        }
    }

    /// Each screen's menu bar strip in Quartz coordinates. With the bar set to hide, the visible
    /// frame reaches the top of the screen, so the bar's own thickness is the least it takes.
    static func menuBars(screens: [(frame: CGRect, visibleFrame: CGRect)], thickness: CGFloat) -> [CGRect] {
        let top = screens.first?.frame.maxY ?? 0
        return screens.map { screen in
            let height = max(screen.frame.maxY - screen.visibleFrame.maxY, thickness)
            return CGRect(x: screen.frame.minX, y: top - screen.frame.maxY, width: screen.frame.width, height: height)
        }
    }

    @MainActor static func currentMenuBars() -> [CGRect] {
        menuBars(screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) }, thickness: NSStatusBar.system.thickness)
    }
}

/// Runs the gate on a thread of its own. The callback never waits for the main thread, so a busy
/// main thread cannot make the system disable the tap and hand a ⌘-press to MenuBarAgent.
final class MenuBarDragCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var gate = MenuBarDragGate()
    private var bars: [CGRect] = []
    private var tap: CFMachPort?
    private var runLoop: CFRunLoop?
    private var active = false
    private var stopAfterRelease = false
    private let deliver: @MainActor (MenuBarDragGate.Signal) -> Void

    init(deliver: @escaping @MainActor (MenuBarDragGate.Signal) -> Void) { self.deliver = deliver }

    var isRunning: Bool { lock.withLock { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false } }

    /// Starts watching the given Quartz menu bar strips, or updates them while running.
    @MainActor @discardableResult func start(bars: [CGRect]) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let starting = lock.withLock {
            self.bars = bars; stopAfterRelease = false
            defer { active = true }
            return !active
        }
        guard starting else { return true }
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            run(ready)
        }
        thread.name = "Cabinet menu bar drag capture"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return isRunning
    }

    /// A capture in progress keeps the tap until its release, so the rest of the gesture never reaches the menu bar.
    func stop() {
        let finished: CFRunLoop? = lock.withLock {
            guard active else { return nil }
            if gate.capturing { stopAfterRelease = true; return nil }
            return detach()
        }
        if let finished { CFRunLoopStop(finished) }
    }

    private func run(_ ready: DispatchSemaphore) {
        let mask = [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                return Unmanaged<MenuBarDragCapture>.fromOpaque(context).takeUnretainedValue().receive(type, event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0) else {
            lock.withLock { active = false }
            ready.signal(); return
        }
        let current = CFRunLoopGetCurrent()
        CFRunLoopAddSource(current, source, .commonModes)
        let stopped = lock.withLock {
            // stop() may have run before the tap existed.
            guard active else { return true }
            tap = created; runLoop = current
            CGEvent.tapEnable(tap: created, enable: true)
            return false
        }
        ready.signal()
        if !stopped { CFRunLoopRun() }
        CGEvent.tapEnable(tap: created, enable: false)
        CFRunLoopRemoveSource(current, source, .commonModes)
        CFMachPortInvalidate(created)
    }

    /// Call with the lock held.
    private func detach() -> CFRunLoop? {
        defer { tap = nil; runLoop = nil; active = false; stopAfterRelease = false; gate = MenuBarDragGate() }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        return runLoop
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let point = event.location, flags = event.flags
        let (outcome, finished): (MenuBarDragGate.Outcome, CFRunLoop?) = lock.withLock {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput, let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            let inBar = bars.contains { $0.contains(point) }
            let outcome = gate.handle(type, at: point, command: flags.contains(.maskCommand),
                                      option: flags.contains(.maskAlternate), inBar: inBar)
            let finished = stopAfterRelease && !gate.capturing ? detach() : nil
            return (outcome, finished)
        }
        if let signal = outcome.signal {
            let deliver = deliver
            DispatchQueue.main.async { MainActor.assumeIsolated { deliver(signal) } }
        }
        if let finished { CFRunLoopStop(finished) }
        if outcome.consume { return nil }
        if outcome.stripCommand { event.flags.remove(.maskCommand) }
        return Unmanaged.passUnretained(event)
    }
}
