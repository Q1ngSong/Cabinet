import Foundation

/// Runs main-actor work at a time on its clock. The app uses real time; tests substitute a
/// clock that only moves when told to, so delayed actions never really wait.
@MainActor
public protocol DeadlineScheduler: AnyObject {
    /// Seconds on a monotonic clock.
    var now: TimeInterval { get }
    /// Runs `work` once `now` reaches `deadline`, unless cancelled first.
    func schedule(at deadline: TimeInterval, _ work: @escaping @MainActor () -> Void) -> ScheduledAction
}

@MainActor
public final class ScheduledAction {
    private var onCancel: (() -> Void)?

    public init(onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }

    public func cancel() {
        onCancel?()
        onCancel = nil
    }
}

@MainActor
public final class SystemDeadlineScheduler: DeadlineScheduler {
    public init() {}

    public var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    public func schedule(at deadline: TimeInterval, _ work: @escaping @MainActor () -> Void) -> ScheduledAction {
        let delay = max(0, deadline - now)
        let task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            work()
        }
        return ScheduledAction { task.cancel() }
    }
}
