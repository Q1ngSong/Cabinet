import AppKit
import Foundation

/// The system input menu has a persistent visibility switch, separate from app restrictions.
@MainActor
protocol InputMenuVisibilityBackend: AnyObject {
    var isAvailable: Bool { get }
    var failureReason: String? { get }
    /// Reports an external visibility choice until the next apply or reset.
    var requiresExplicitResume: Bool { get }
    func apply(hidden: Bool) async -> Bool
    func reset()
}

extension InputMenuVisibilityBackend {
    var requiresExplicitResume: Bool { false }
}

/// Temporarily owns the input-menu switch and records its original value before changing it.
/// A killed process cannot undo this system setting; the next launch recovers the saved value.
@MainActor
final class NativeInputMenuVisibility: InputMenuVisibilityBackend {
    struct Hooks {
        var available: () -> Bool
        var readVisible: () -> Bool?
        var postVisible: (Bool) -> Void
        var loadOriginal: () -> Bool?
        var saveOriginal: (Bool?) -> Bool
        var wait: () async -> Void
        var isHostLaunch: (Notification) -> Bool = { note in
            (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                .bundleIdentifier?.lowercased() == "com.apple.textinputmenuagent"
        }
    }

    static let shared = NativeInputMenuVisibility(hooks: .live,
        workspaceNotifications: NSWorkspace.shared.notificationCenter)
    nonisolated static let recoveryKey = "cabinet.menuBar.inputMenuOriginalVisibility"
    private let hooks: Hooks
    private let notifications: NotificationCenter
    private let workspaceNotifications: NotificationCenter?
    private let attempts: Int
    private var original: Bool?
    private var generation: UInt64 = 0
    private var holdingHidden = false
    private var needsRecovery = false
    private var recovery: Task<Bool, Never>?
    private var terminationObserver: NSObjectProtocol?
    private var launchObserver: NSObjectProtocol?
    private(set) var failureReason: String?
    private(set) var requiresExplicitResume = false

    var isAvailable: Bool { hooks.available() }

    init(hooks: Hooks, notifications: NotificationCenter = .default,
         workspaceNotifications: NotificationCenter? = nil, attempts: Int = 12) {
        self.hooks = hooks
        self.notifications = notifications
        self.workspaceNotifications = workspaceNotifications
        self.attempts = attempts
        original = hooks.loadOriginal()
        terminationObserver = notifications.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reset() }
        }
        launchObserver = workspaceNotifications?.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, self.needsRecovery, self.hooks.isHostLaunch(note) else { return }
                self.reset()
            }
        }
        // Recovery is independent of the menu-bar module and Accessibility availability.
        if original != nil { reset() }
    }

    deinit {
        if let terminationObserver { notifications.removeObserver(terminationObserver) }
        if let launchObserver { workspaceNotifications?.removeObserver(launchObserver) }
    }

    func apply(hidden: Bool) async -> Bool {
        requiresExplicitResume = false
        if needsRecovery, recovery == nil { reset() }
        let entryGeneration = generation
        if let recovery {
            let recovered = await recovery.value
            guard entryGeneration == generation, recovered, !Task.isCancelled else { return false }
        }
        guard !Task.isCancelled else { reset(); return false }
        if !hidden, original == nil { failureReason = nil; return true }
        guard isAvailable else {
            failureReason = "The system input menu is unavailable."
            reset()
            return false
        }
        if !hidden {
            guard original != nil else { failureReason = nil; return true }
            reset()
            return await recovery?.value ?? (original == nil)
        }
        generation &+= 1
        let request = generation
        failureReason = nil
        if holdingHidden {
            guard let visible = hooks.readVisible() else {
                failureReason = "Could not read the system input menu visibility."
                reset()
                return false
            }
            if !visible { return true }
            // A user or another controller made it visible. Relinquish ownership rather
            // than repeatedly hiding it or restoring a value that overrides that choice.
            relinquishOwnership(keeping: visible)
            failureReason = "The system input menu was changed outside Cabinet."
            requiresExplicitResume = true
            return false
        }
        if original == nil {
            guard let visible = hooks.readVisible() else {
                failureReason = "Could not read the system input menu visibility."
                return false
            }
            guard hooks.saveOriginal(visible) else {
                failureReason = "Could not save the system input menu recovery state."
                return false
            }
            original = visible
        }
        hooks.postVisible(false)
        let succeeded = await confirm(false, generation: request)
        guard generation == request else { return false }
        if succeeded, !Task.isCancelled {
            holdingHidden = true
            return true
        }
        failureReason = "The system input menu did not confirm hiding."
        reset()
        return false
    }

    /// Sends restoration before returning. The journal remains until a later read confirms it.
    func reset() {
        requiresExplicitResume = false
        generation &+= 1
        recovery?.cancel()
        recovery = nil
        if holdingHidden, hooks.readVisible() == true {
            relinquishOwnership(keeping: true)
        }
        holdingHidden = false
        guard let original else { needsRecovery = false; return }
        needsRecovery = true
        let request = generation
        // Send even if read-back already matches: a preceding hide notification may still
        // be queued, and the restoring notification must follow it in that same sequence.
        hooks.postVisible(original)
        recovery = Task { [weak self] in
            guard let self else { return false }
            guard await confirm(original, generation: request), generation == request else {
                if generation == request {
                    failureReason = "The system input menu did not confirm restoration."
                    recovery = nil
                }
                return false
            }
            guard hooks.saveOriginal(nil) else {
                failureReason = "Could not clear the system input menu recovery state."
                recovery = nil
                return false
            }
            self.original = nil
            needsRecovery = false
            recovery = nil
            return true
        }
    }

    /// A confirmed hide followed by visibility means a newer external choice owns the switch.
    private func relinquishOwnership(keeping visible: Bool) {
        holdingHidden = false
        original = visible
        if hooks.saveOriginal(visible), hooks.saveOriginal(nil) { original = nil }
    }

    private func confirm(_ visible: Bool, generation request: UInt64) async -> Bool {
        var matchingReads = 0
        for _ in 0..<attempts {
            await hooks.wait()
            guard generation == request, !Task.isCancelled else { return false }
            matchingReads = hooks.readVisible() == visible ? matchingReads + 1 : 0
            if matchingReads >= 2 { return true }
        }
        return false
    }
}

private extension NativeInputMenuVisibility.Hooks {
    static var live: Self {
        let domain = "com.apple.TextInputMenu" as CFString
        let recoveryDomain = AppIdentity.bundleIdentifier as CFString
        let recoveryKey = NativeInputMenuVisibility.recoveryKey as CFString
        func read(_ key: CFString, _ domain: CFString) -> Bool? {
            guard CFPreferencesAppSynchronize(domain),
                  let value = CFPreferencesCopyAppValue(key, domain),
                  CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
            return (value as? NSNumber)?.boolValue
        }
        return Self(
            available: { ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
                && NSWorkspace.shared.runningApplications.contains {
                    $0.bundleIdentifier?.lowercased() == "com.apple.textinputmenuagent"
                } },
            readVisible: { read("visible" as CFString, domain) },
            postVisible: { visible in
                let action = visible ? "statusItemInsert" : "statusItemRemove"
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name("com.apple.controlcenter.setting." + action), object: nil,
                    userInfo: ["identifier": "TextInputMenu"], deliverImmediately: true)
            },
            loadOriginal: { read(recoveryKey, recoveryDomain) },
            saveOriginal: { value in
                CFPreferencesSetAppValue(recoveryKey, value.map { $0 ? kCFBooleanTrue : kCFBooleanFalse }, recoveryDomain)
                guard CFPreferencesAppSynchronize(recoveryDomain) else { return false }
                let saved = CFPreferencesCopyAppValue(recoveryKey, recoveryDomain)
                guard let value else { return saved == nil }
                guard let saved, CFGetTypeID(saved) == CFBooleanGetTypeID() else { return false }
                return (saved as? NSNumber)?.boolValue == value
            },
            wait: { try? await Task.sleep(for: .milliseconds(100)) })
    }
}
