import AppKit
import Darwin

/// Replaces application and system-control allow-lists; application siblings still share visibility.
@MainActor
protocol MenuBarVisibilityBackend: AnyObject {
    var isAvailable: Bool { get }
    var failureReason: String? { get }
    func apply(allowedBundleIdentifiers: Set<String>, allowedSystemItems: Set<Int>) async -> Bool
    func reset()
}

extension MenuBarVisibilityBackend {
    func apply(allowedBundleIdentifiers: Set<String>) async -> Bool {
        await apply(allowedBundleIdentifiers: allowedBundleIdentifiers,
                    allowedSystemItems: NativeMenuBarSystemItem.allowedByDefault)
    }
}

/// One restriction lease. Tests supply leases that never contact MenuBarAgent.
@MainActor
protocol MenuBarVisibilityAssertion: AnyObject {
    func activate(_ completion: @escaping @MainActor (String?) -> Void)
    func invalidate()
}

/// macOS 27's private assessment-mode restriction, resolved only when requested.
/// The caller supplies complete app and system-control allow-lists, including every item to keep.
@MainActor
final class NativeMenuBarVisibility: MenuBarVisibilityBackend {
    struct Hooks {
        var unavailableReason: () -> String?
        var assertion: (Set<String>, Set<Int>) -> (any MenuBarVisibilityAssertion)?
    }

    private struct Allowlist: Equatable {
        let bundles: Set<String>
        let systemItems: Set<Int>

        func intersection(_ other: Self) -> Self {
            Self(bundles: bundles.intersection(other.bundles), systemItems: systemItems.intersection(other.systemItems))
        }
    }

    private struct Active {
        let assertion: any MenuBarVisibilityAssertion
        let allowlist: Allowlist
    }

    private struct Pending {
        let generation: UInt64
        let assertion: any MenuBarVisibilityAssertion
        let allowlist: Allowlist
        let continuation: CheckedContinuation<Bool, Never>
        var timeout: ScheduledAction?
    }

    private let hooks: Hooks
    private let scheduler: any DeadlineScheduler
    private let timeout: TimeInterval
    private let notifications: NotificationCenter
    private var generation: UInt64 = 0
    private var active: Active?
    private var pending: Pending?
    private var terminationObserver: NSObjectProtocol?
    private(set) var failureReason: String?

    var isAvailable: Bool { hooks.unavailableReason() == nil }

    init(hooks: Hooks? = nil, scheduler: (any DeadlineScheduler)? = nil, timeout: TimeInterval = 2,
         notifications: NotificationCenter = .default) {
        self.hooks = hooks ?? Hooks(unavailableReason: RuntimeAssertion.unavailableReason,
                                   assertion: RuntimeAssertion.make)
        self.scheduler = scheduler ?? SystemDeadlineScheduler()
        self.timeout = timeout
        self.notifications = notifications
        failureReason = self.hooks.unavailableReason()
        terminationObserver = notifications.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reset() }
        }
    }

    deinit {
        if let terminationObserver { notifications.removeObserver(terminationObserver) }
        let assertion = active?.assertion
        Task { @MainActor in assertion?.invalidate() }
    }

    func apply(allowedBundleIdentifiers: Set<String>, allowedSystemItems: Set<Int>) async -> Bool {
        generation &+= 1
        let request = generation
        cancelPending()
        guard !Task.isCancelled else { failOpen("Menu bar visibility was cancelled."); return false }
        if let reason = hooks.unavailableReason() { failOpen(reason); return false }
        let target = Allowlist(bundles: allowedBundleIdentifiers, systemItems: allowedSystemItems)
        if let current = active?.allowlist {
            // Concurrent assertions allow the union of their items. Retire outgoing items
            // through the common allowlist before admitting incoming ones, retaining
            // shared/unassigned icons without intentionally lifting every restriction.
            // Native invalidation is asynchronous; this ordering is not a render fence.
            let common = current.intersection(target)
            if common != current, common != target {
                guard await activate(common, request: request), generation == request else { return false }
            }
        }
        guard generation == request else { return false }
        guard !Task.isCancelled else { failOpen("Menu bar visibility was cancelled."); return false }
        return await activate(target, request: request)
    }

    private func activate(_ allowlist: Allowlist, request: UInt64) async -> Bool {
        guard let assertion = hooks.assertion(allowlist.bundles, allowlist.systemItems) else {
            failOpen("Could not create the menu bar visibility restriction.")
            return false
        }
        failureReason = nil
        let succeeded = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                pending = Pending(generation: request, assertion: assertion, allowlist: allowlist, continuation: continuation)
                pending?.timeout = scheduler.schedule(at: scheduler.now + timeout) { [weak self, weak assertion] in
                    guard let self, let assertion, self.pending?.assertion === assertion else { return }
                    self.finish(request, error: "Menu bar visibility activation timed out.")
                }
                assertion.activate { [weak self, weak assertion] error in
                    guard let self, let assertion, self.pending?.generation == request,
                          self.pending?.assertion === assertion else {
                        // A reset, replacement or timeout may precede a delayed successful activation.
                        assertion?.invalidate()
                        return
                    }
                    self.finish(request, error: error)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finish(request, error: "Menu bar visibility was cancelled.")
            }
        }
        if Task.isCancelled, generation == request {
            failOpen("Menu bar visibility was cancelled.")
            return false
        }
        return succeeded && generation == request
    }

    /// Requests release on the main actor, including an activation in flight.
    /// The system processes invalidation asynchronously; return does not confirm rendering.
    func reset() {
        generation &+= 1
        cancelPending()
        active?.assertion.invalidate()
        active = nil
        failureReason = nil
    }

    private func cancelPending() {
        guard let previous = pending else { return }
        pending = nil
        previous.timeout?.cancel()
        previous.assertion.invalidate()
        previous.continuation.resume(returning: false)
    }

    private func failOpen(_ reason: String) {
        cancelPending()
        active?.assertion.invalidate()
        active = nil
        failureReason = reason
    }

    private func finish(_ request: UInt64, error: String?) {
        guard let current = pending, current.generation == request else { return }
        pending = nil
        current.timeout?.cancel()
        if let error {
            current.assertion.invalidate()
            active?.assertion.invalidate()
            active = nil
            failureReason = error
        } else {
            // Adjacent handoff lists are subsets of one another; request retirement
            // before continuing to the next stage, while retaining the replacement.
            active?.assertion.invalidate()
            active = Active(assertion: current.assertion, allowlist: current.allowlist)
            failureReason = nil
        }
        current.continuation.resume(returning: error == nil)
    }
}

/// The framework uses Objective-C objects but has no public SDK declarations.
/// Selector checks cannot make its undocumented ABI a supported Apple contract.
@MainActor
final class RuntimeAssertion: MenuBarVisibilityAssertion {
    private final class Lifetime { var invalidated = false }
    private static let framework = dlopen(
        "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW | RTLD_LOCAL)
    private static let configurationInit = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let activation = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let invalidation = NSSelectorFromString("invalidate")
    private let object: NSObject
    private let configuration: NSObject
    private let lifetime = Lifetime()

    init(object: NSObject, configuration: NSObject) {
        self.object = object
        self.configuration = configuration
    }

    static func unavailableReason() -> String? {
        guard #available(macOS 27, *) else { return "Native menu bar visibility requires macOS 27 or later." }
        guard framework != nil,
              let configuration = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let assertion = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              configuration.instancesRespond(to: configurationInit),
              assertion.instancesRespond(to: activation), assertion.instancesRespond(to: invalidation) else {
            return "This macOS does not provide the native menu bar visibility interface."
        }
        return nil
    }

    static func make(_ bundles: Set<String>, _ systemItems: Set<Int>) -> (any MenuBarVisibilityAssertion)? {
        guard unavailableReason() == nil,
              let configurationType = NSClassFromString("MBAssessmentModeConfiguration"),
              let assertionType = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              let configuration = makeConfiguration(type: configurationType,
                  bundles: bundles, systemItems: systemItems) else { return nil }
        return RuntimeAssertion(object: assertionType.init(), configuration: configuration)
    }

    /// Shared with the bridge test so the real Objective-C initializer receives both exact lists.
    static func makeConfiguration(type: AnyClass, bundles: Set<String>, systemItems: Set<Int>) -> NSObject? {
        guard let allocated = (type as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() else { return nil }
        return allocated.perform(configurationInit,
            with: systemItems.sorted().map(NSNumber.init(value:)) as NSArray,
            with: bundles.sorted() as NSArray)?.takeRetainedValue() as? NSObject
    }

    func activate(_ completion: @escaping @MainActor (String?) -> Void) {
        // The framework retains this block until activation finishes. A nonescaping
        // parameter traps as soon as Objective-C keeps it after this call returns.
        typealias Activate = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (NSError?) -> Void) -> Void
        let activate = unsafeBitCast(object.method(for: Self.activation), to: Activate.self)
        let lifetime = lifetime
        activate(object, Self.activation, configuration) { [weak object] error in
            let message = error?.localizedDescription
            Task { @MainActor in
                if lifetime.invalidated { object?.perform(Self.invalidation) }
                completion(message)
            }
        }
    }

    func invalidate() {
        guard !lifetime.invalidated else { return }
        lifetime.invalidated = true
        object.perform(Self.invalidation)
    }

    deinit {
        let object = object, lifetime = lifetime
        Task { @MainActor in
            guard !lifetime.invalidated else { return }
            lifetime.invalidated = true
            object.perform(Self.invalidation)
        }
    }
}
