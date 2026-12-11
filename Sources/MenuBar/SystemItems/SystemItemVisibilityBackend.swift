import Foundation

/// A persistent system icon switch, independent of the application assessment allowlist.
@MainActor
protocol SystemItemVisibilityBackend: AnyObject {
    var isAvailable: Bool { get }
    var failureReason: String? { get }
    /// Reports an external visibility choice until the next apply or reset.
    var requiresExplicitResume: Bool { get }
    func apply(hidden: Bool) async -> Bool
    func reset()
}

extension SystemItemVisibilityBackend {
    var requiresExplicitResume: Bool { false }
}
