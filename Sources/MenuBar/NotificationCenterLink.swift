import AppKit
import ApplicationServices

/// The Beta restores rows on the observed target state, never on a guessed animation duration.
@MainActor
final class NotificationCenterClickSession {
    enum Outcome: Equatable { case opened, closed, ignored, cancelled, releaseFailed, openFailed }
    struct Hooks {
        var wanted: () -> Bool
        var begin: () async -> UUID?
        var owns: (UUID) -> Bool
        var restore: (UUID) async -> Void
        var inactive: () -> Bool?
        var panelOpen: () -> Bool?
        var click: (CGPoint) -> Bool
        var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
        var pause: () async -> Void = { try? await Task.sleep(for: .milliseconds(40)) }
    }
    let hooks: Hooks
    init(hooks: Hooks) { self.hooks = hooks }

    func handleClick(at point: CGPoint, panelWasOpen: Bool? = false) async -> Outcome {
        guard let panelWasOpen, hooks.wanted(), hooks.inactive() == false,
              hooks.panelOpen() == panelWasOpen else { return .ignored }
        guard let token = await hooks.begin() else { return .ignored }
        let outcome = await toggle(at: point, token: token, opening: !panelWasOpen)
        await hooks.restore(token)
        return outcome
    }

    private func toggle(at point: CGPoint, token: UUID, opening: Bool) async -> Outcome {
        func valid() -> Bool { hooks.wanted() && hooks.owns(token) }
        let releaseDeadline = hooks.now() + 2
        while valid(), hooks.inactive() != true, hooks.now() < releaseDeadline { await hooks.pause() }
        guard valid() else { return .cancelled }
        guard hooks.inactive() == true else { return .releaseFailed }
        // The original physical click may already have completed or begun the toggle.
        let openingDeadline = hooks.now() + 3
        while valid(), hooks.panelOpen() == nil, hooks.now() < openingDeadline { await hooks.pause() }
        guard valid() else { return .cancelled }
        let completed: Outcome = opening ? .opened : .closed
        if hooks.panelOpen() == opening { return completed }
        guard hooks.panelOpen() == !opening, hooks.click(point) else { return .openFailed }
        while valid(), hooks.now() < openingDeadline {
            if hooks.panelOpen() == opening { return completed }
            await hooks.pause()
        }
        return valid() ? .openFailed : .cancelled
    }
}

/// Watches only normal date clicks. Modified clicks and Command-drag retain native behavior.
@MainActor
final class NotificationCenterLink {
    static let replayTag: Int64 = 0x4341424E43
    private let service: NativeMenuBarService
    private let restriction = NativeVisibilityRestrictionMonitor()
    private let log = DiagnosticLog("notification-center-beta")
    private var enabled = false
    private var started = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0
    private var down: (point: CGPoint, panelWasOpen: Bool?)?

    init(service: NativeMenuBarService) { self.service = service }

    func start(enabled: Bool) { started = true; setEnabled(enabled) }
    func setEnabled(_ value: Bool) {
        enabled = value
        if !value { generation &+= 1; removeTap(); restriction.stop() }
        else { refresh() }
    }
    func refresh() {
        guard started, enabled else { return }
        guard AXIsProcessTrusted() else {
            generation &+= 1; removeTap(); restriction.stop()
            return
        }
        restriction.start()
        guard tap == nil else { return }
        let mask = [CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown]
            .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(mask), callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                MainActor.assumeIsolated {
                    Unmanaged<NotificationCenterLink>.fromOpaque(context).takeUnretainedValue().receive(type, event)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
                log.problem("Cannot observe date clicks with the current Accessibility permission")
                return
            }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        CGEvent.tapEnable(tap: tap, enable: true)
    }
    func stop() {
        started = false; enabled = false; generation &+= 1
        removeTap(); restriction.stop()
    }
    private func removeTap() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil; tap = nil; down = nil
    }
    private func receive(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            down = nil
            if enabled, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard event.getIntegerValueField(.eventSourceUserData) != Self.replayTag else { return }
        if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type), task != nil {
            generation &+= 1
        }
        let modified = !event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty
        if type == .leftMouseDown {
            down = !modified && Self.isInMenuBar(event.location)
                ? (event.location, Self.panelWindowVisible()) : nil
            return
        }
        guard type == .leftMouseUp else { return }
        let origin = down; down = nil
        guard !modified, let origin, hypot(event.location.x - origin.point.x, event.location.y - origin.point.y) < 4,
              task == nil, enabled, started, !service.visibilityIsSuspended else { return }
        let point = event.location
        // Hit-testing happens after the tap callback returns, so AX cannot stall input delivery.
        let request = generation
        task = Task { [weak self] in
            guard let self else { return }
            defer { task = nil }
            guard generation == request, Self.clock(at: point) != nil else { return }
            restriction.start()
            let session = NotificationCenterClickSession(hooks: .init(
                wanted: { [weak self] in self?.enabled == true && self?.started == true && self?.generation == request },
                begin: { [service] in await service.beginNotificationCenterReveal() },
                owns: { [service] in service.ownsNotificationCenterReveal($0) },
                restore: { [service] in await service.endNotificationCenterReveal($0) },
                inactive: { [restriction] in restriction.inactive },
                panelOpen: Self.panelOpen,
                click: Self.clickClock))
            let outcome = await session.handleClick(at: point, panelWasOpen: origin.panelWasOpen)
            if outcome == .releaseFailed || outcome == .openFailed {
                log.problem("Date link failed: \(outcome); row restoration requested")
            } else { log.note("Date link: \(outcome)") }
        }
    }

    static func panelOpen() -> Bool? {
        guard AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui")
            .first else { return nil }
        guard let expanded = AXRead.attribute(AXRead.application(app.processIdentifier), "AXExpanded") as? Bool,
              let visible = panelWindowVisible() else { return nil }
        // AXExpanded changes before the opening/closing animation finishes.
        return expanded == visible ? expanded : nil
    }

    private static func panelWindowVisible() -> Bool? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        return windows.contains {
            guard ($0[kCGWindowOwnerPID as String] as? Int) == Int(app.processIdentifier),
                  ($0[kCGWindowLayer as String] as? Int ?? -1) >= 0,
                  ($0[kCGWindowAlpha as String] as? Double ?? 0) > 0,
                  let bounds = $0[kCGWindowBounds as String] as? [String: Double] else { return false }
            // macOS 27 desktop widgets occupy negative layers; the expanded panel is a large window.
            return (bounds["Width"] ?? 0) > 300 && (bounds["Height"] ?? 0) > 300
        }
    }

    private static func isInMenuBar(_ point: CGPoint) -> Bool {
        NSScreen.screens.contains { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            let bounds = CGDisplayBounds(number.uint32Value)
            let height = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top)
            return CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: height).contains(point)
        }
    }

    private static func clock(at point: CGPoint) -> AXUIElement? {
        let root = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(root, 0.1)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(root, Float(point.x), Float(point.y), &hit) == .success else { return nil }
        var node = hit
        for _ in 0..<4 {
            guard let current = node else { return nil }
            AXUIElementSetMessagingTimeout(current, 0.1)
            if AXRead.attribute(current, kAXIdentifierAttribute) as? String == "com.apple.menuextra.clock" {
                var pid: pid_t = 0
                guard AXUIElementGetPid(current, &pid) == .success,
                      let owner = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier?.lowercased(),
                      ["com.apple.menubaragent", "com.apple.controlcenter"].contains(owner),
                      let frame = try? AXRead.frame(of: current).get(), !frame.isEmpty, frame.contains(point) else { return nil }
                return current
            }
            node = AXRead.element(AXRead.attribute(current, kAXParentAttribute))
        }
        return nil
    }

    private static func clickClock(at point: CGPoint) -> Bool {
        guard clock(at: point) != nil, let cursor = CGEvent(source: nil)?.location,
              hypot(cursor.x - point.x, cursor.y - point.y) < 4 else { return false }
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) else { return false }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.eventSourceUserData, value: replayTag)
            event.post(tap: .cghidEventTap)
        }
        return true
    }
}
