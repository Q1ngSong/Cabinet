import AppKit
import Carbon

enum CabinetCommand: UInt32, CaseIterable {
    case openTray = 1, nextRow = 2, previousRow = 3, openSettings = 4
    var title: String {
        switch self {
        case .openTray: L10n.text("shortcuts.openTray")
        case .nextRow: L10n.text("shortcuts.nextRow")
        case .previousRow: L10n.text("shortcuts.previousRow")
        case .openSettings: L10n.text("shortcuts.openSettings")
        }
    }
    var defaultShortcut: CabinetShortcut {
        let code: Int
        let key: String
        switch self {
        case .openTray: code = kVK_ANSI_M; key = "M"
        case .nextRow: code = kVK_RightArrow; key = "→"
        case .previousRow: code = kVK_LeftArrow; key = "←"
        case .openSettings: code = kVK_ANSI_Slash; key = "/"
        }
        return CabinetShortcut(keyCode: UInt32(code), modifiers: UInt32(optionKey), key: key)
    }
}

enum CabinetShortcutAction: Hashable {
    case command(CabinetCommand)
    case row(String)
}

struct CabinetShortcut: Codable, Equatable, Sendable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String
    var label: String {
        return [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined()
            + (keyCode == kVK_Space ? L10n.text("shortcuts.space") : key)
    }
    var isValid: Bool {
        keyCode <= 127 && modifiers & UInt32(controlKey | optionKey | cmdKey) != 0
            && modifiers & ~UInt32(controlKey | optionKey | shiftKey | cmdKey) == 0
    }
    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }
    init(event: NSEvent) {
        keyCode = UInt32(event.keyCode)
        modifiers = Self.carbonModifiers(event.modifierFlags.rawValue)
        let special: [UInt16: String] = [123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 48: "⇥", 49: "Space", 51: "⌫"]
        key = special[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "\(event.keyCode)"
    }
    static func rowDefault(_ index: Int) -> Self? {
        let codes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                     kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        guard codes.indices.contains(index) else { return nil }
        return Self(keyCode: UInt32(codes[index]), modifiers: UInt32(optionKey), key: String(index + 1))
    }
    func conflicts(with other: Self) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }
    private static func carbonModifiers(_ raw: UInt) -> UInt32 {
        let flags = NSEvent.ModifierFlags(rawValue: raw)
        return [(NSEvent.ModifierFlags.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)]
            .reduce(0) { $0 | (flags.contains($1.0) ? UInt32($1.1) : 0) }
    }
}
