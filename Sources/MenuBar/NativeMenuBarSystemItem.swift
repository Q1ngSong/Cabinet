/// Values resolved from MBSystemItemIdentifier on macOS 27. Unknown controls stay unassigned.
enum NativeMenuBarSystemItem: Int, CaseIterable, Sendable {
    case battery = 0, bluetooth, clock, display, keyboard, sound, wifi, screenMirroring, controlCenter

    /// Preserve the permissive input range; only the nine verified values are controllable.
    static let allowedByDefault = Set(0...255)

    var identifier: String {
        let name: String
        switch self {
        case .battery: name = "battery"
        case .bluetooth: name = "bluetooth"
        case .clock: name = "clock"
        case .display: name = "display"
        case .keyboard: name = "keyboard-brightness"
        case .sound: name = "sound"
        case .wifi: name = "wifi"
        case .screenMirroring: name = "screen-mirroring"
        case .controlCenter: name = "controlcenter"
        }
        return "com.apple.menuextra." + name
    }

    var selectionKey: String {
        "com.apple.controlcenter:id:" + identifier
    }

    init?(identifier: String) {
        let identifier = identifier.lowercased()
        if identifier == "com.apple.menuextra.keyboard" { self = .keyboard; return }
        guard let found = Self.allCases.first(where: { $0.identifier == identifier }) else { return nil }
        self = found
    }

    init?(selectionKey: String) {
        let key = selectionKey.lowercased(), prefix = "com.apple.controlcenter:id:"
        guard key.hasPrefix(prefix) else { return nil }
        self.init(identifier: String(key.dropFirst(prefix.count)))
    }

    static func identify(owner: String, identifier: String?) -> Self? {
        let owner = owner.lowercased()
        guard ["com.apple.controlcenter", "com.apple.menubaragent"].contains(owner), let identifier else { return nil }
        return Self(identifier: identifier)
    }
}
