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

    public init(id: String, title: String, bundleID: String, frame: CGRect, selectionKey: String? = nil, sourceFrame: CGRect? = nil, isVisible: Bool = true, canMove: Bool = true, systemIdentifier: String? = nil) {
        self.id = id
        self.title = title
        self.bundleID = bundleID
        self.frame = frame
        self.selectionKey = selectionKey ?? id
        self.sourceFrame = sourceFrame ?? frame
        self.isVisible = isVisible
        self.canMove = canMove && bundleID != Self.managerBundleID && MenuBarRows.accepts(self.selectionKey)
        self.systemIdentifier = systemIdentifier
    }
}

/// Original-item discovery and native row configuration. Frames are Quartz.
@MainActor
public protocol MenuBarService: AnyObject {
    var isAvailable: Bool { get }
    /// App-level native visibility does not move items or require captured previews.
    var usesNativeVisibility: Bool { get }
    /// Recovery has released native restrictions until the next explicit configuration change.
    var visibilityIsSuspended: Bool { get }
    var unavailableReason: String? { get }
    var selectedKeys: Set<String> { get }
    var currentRow: Int { get }
    var rowConfiguration: MenuBarRows { get }
    /// Changes when editor item content changes, excluding position and visibility. Nil means unknown.
    var inventoryRevision: Int? { get }
    /// Applies memberships and selection together. Nil retains the current index, clamped to the new rows.
    /// A hidden selection advances to the next visible row, wrapping at the end.
    /// An explicit index outside the new configuration is rejected without changing it.
    func configureRows(_ configuration: MenuBarRows, selecting row: Int?) async -> Bool
    func switchRow(to row: Int) async -> Bool
    func assign(_ item: MenuBarItem, to row: Int?, at location: CGPoint?) async -> Bool
    /// Restores visibility. Native visibility stays paused; the legacy backend rebuilds its current row.
    func resetLayout() async -> Bool
    /// Recreates legacy spacers at default positions, or releases native restrictions. Rows are kept.
    func rebuildLayout() async -> Bool
    func start()
    func stop()
    func inventory() async -> [MenuBarItem]
    func inventory(on display: CGDirectDisplayID) async -> [MenuBarItem]
    /// Item metadata or row configuration changed; this never requests image capture.
    func changes() -> AsyncStream<Void>
}

public extension MenuBarService {
    var usesNativeVisibility: Bool { false }
    var visibilityIsSuspended: Bool { false }
    var unavailableReason: String? { nil }
    var inventoryRevision: Int? { nil }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    func inventory(on display: CGDirectDisplayID) async -> [MenuBarItem] { await inventory() }
    var currentRow: Int { 0 }
    func configureRows(_ configuration: MenuBarRows) async -> Bool {
        await configureRows(configuration, selecting: nil)
    }
    func configureRows(_ configuration: MenuBarRows, selecting row: Int?) async -> Bool { false }
    func switchRow(to row: Int) async -> Bool { false }
    func assign(_ item: MenuBarItem, to row: Int?, at location: CGPoint?) async -> Bool { false }
    func resetLayout() async -> Bool { false }
    func rebuildLayout() async -> Bool { false }
}
