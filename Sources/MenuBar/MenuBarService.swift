import CoreGraphics

/// A selectable menu-bar entry: one app bundle or supported system control on macOS 27.
public struct MenuBarItem: Identifiable, Equatable, Sendable {
    public static let managerBundleID = AppIdentity.bundleIdentifier
    public let id: String
    public let title: String
    public let bundleID: String
    public let frame: CGRect
    public let selectionKey: String
    public let sourceFrame: CGRect
    public let isVisible: Bool
    public let canMove: Bool
    /// A native system control's stable identifier; its host bundle is not its visibility scope.
    public let systemIdentifier: String?
    /// Physical scan owner; app-level row membership still uses selectionKey.
    public let ownerPID: Int32?

    public init(id: String, title: String, bundleID: String, frame: CGRect, selectionKey: String? = nil, sourceFrame: CGRect? = nil, isVisible: Bool = true, canMove: Bool = true, systemIdentifier: String? = nil, ownerPID: Int32? = nil) {
        self.id = id
        self.title = title
        self.bundleID = bundleID
        self.frame = frame
        self.selectionKey = selectionKey ?? id
        self.sourceFrame = sourceFrame ?? frame
        self.isVisible = isVisible
        self.canMove = canMove && bundleID != Self.managerBundleID && MenuBarRows.accepts(self.selectionKey)
        self.systemIdentifier = systemIdentifier
        self.ownerPID = ownerPID
    }
}

/// Original-item discovery and native row configuration. Frames are Quartz.
@MainActor
public protocol MenuBarService: AnyObject {
    var isAvailable: Bool { get }
    /// Recovery has released native restrictions until the next explicit configuration change.
    var visibilityIsSuspended: Bool { get }
    var unavailableReason: String? { get }
    var diagnosticDetails: [String] { get }
    var selectedKeys: Set<String> { get }
    var currentRow: Int { get }
    var rowConfiguration: MenuBarRows { get }
    /// Changes when editor item content changes, excluding position and visibility. Nil means unknown.
    var inventoryRevision: Int? { get }
    /// A membership-only edit with no selection keeps the active row, including a shortcut visit.
    /// Explicit selections and layout changes advance a hidden row to the next visible one.
    /// An explicit index outside the new configuration is rejected without changing it.
    func configureRows(_ configuration: MenuBarRows, selecting row: Int?) async -> Bool
    /// Explicit row shortcuts may visit a hidden row without changing its visibility setting.
    func switchRow(to row: Int, allowingHidden: Bool) async -> Bool
    /// Restores visibility and pauses restrictions until the next explicit row action. Memberships are kept.
    func resetLayout() async -> Bool
    func start()
    func stop()
    func inventory() async -> [MenuBarItem]
    /// Item metadata or row configuration changed; this never requests image capture.
    func changes() -> AsyncStream<Void>
}

public extension MenuBarService {
    func switchRow(to row: Int) async -> Bool {
        await switchRow(to: row, allowingHidden: false)
    }
    var unavailableReason: String? { nil }
    var diagnosticDetails: [String] { [] }
    var inventoryRevision: Int? { nil }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    func configureRows(_ configuration: MenuBarRows) async -> Bool {
        await configureRows(configuration, selecting: nil)
    }
}
