import AppKit
import Carbon
import Observation

enum CabinetCommand: UInt32, CaseIterable, Identifiable {
    case openTray = 1, nextRow = 2, previousRow = 3, openSettings = 4
    var id: UInt32 { rawValue }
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
        let modifiers = self == .openSettings ? optionKey : controlKey | optionKey
        return CabinetShortcut(keyCode: UInt32(code), modifiers: UInt32(modifiers), key: key)
    }
}

struct CabinetShortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let key: String
    var label: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + (keyCode == kVK_Space ? L10n.text("shortcuts.space") : key)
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
        var flags: UInt32 = 0
        for (flag, carbon) in [(NSEvent.ModifierFlags.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)] {
            if event.modifierFlags.contains(flag) { flags |= UInt32(carbon) }
        }
        modifiers = flags
        let special: [UInt16: String] = [123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 48: "⇥", 49: "Space", 51: "⌫"]
        key = special[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "\(event.keyCode)"
    }
}

/// Register only the named hotkeys. No event tap or global pointer interception.
@MainActor @Observable
final class CabinetShortcuts {
    private(set) var values: [CabinetCommand: CabinetShortcut] = [:]
    private var errorKeys: [CabinetCommand: String] = [:]
    var errors: [CabinetCommand: String] { errorKeys.mapValues { L10n.text($0) } }
    @ObservationIgnored var perform: (CabinetCommand) -> Void = { _ in }
    @ObservationIgnored private var references: [CabinetCommand: EventHotKeyRef] = [:]
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for command in CabinetCommand.allCases {
            let saved = defaults.data(forKey: "shortcut.\(command.rawValue)")
                .flatMap { try? JSONDecoder().decode(CabinetShortcut.self, from: $0) }
            var fallback = command.defaultShortcut
            if command == .previousRow, let next = values[.nextRow] {
                let matching = CabinetShortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: next.modifiers, key: "←")
                if !values.values.contains(where: { $0.keyCode == matching.keyCode && $0.modifiers == matching.modifiers }) {
                    fallback = matching
                }
            }
            let shortcut = (saved?.isValid == true ? saved : nil) ?? fallback
            if command == .openSettings, values.values.contains(where: { $0.keyCode == shortcut.keyCode && $0.modifiers == shortcut.modifiers }) {
                errorKeys[command] = "shortcuts.duplicate"
            } else { values[command] = shortcut }
        }
    }

    func start() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                          nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == 0x43414254,
                  let command = CabinetCommand(rawValue: identifier.id) else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<CabinetShortcuts>.fromOpaque(context).takeUnretainedValue().perform(command) }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            for command in CabinetCommand.allCases { errorKeys[command] = "shortcuts.registrationFailed" }
            return
        }
        for command in CabinetCommand.allCases { _ = set(values[command] ?? command.defaultShortcut, for: command) }
    }

    @discardableResult func set(_ shortcut: CabinetShortcut, for command: CabinetCommand) -> Bool {
        guard shortcut.isValid else {
            errorKeys[command] = "shortcuts.modifierRequired"
            return false
        }
        guard !values.contains(where: { $0.key != command && $0.value.keyCode == shortcut.keyCode && $0.value.modifiers == shortcut.modifiers }) else {
            errorKeys[command] = "shortcuts.duplicate"
            return false
        }
        if values[command] == shortcut, references[command] != nil { errorKeys[command] = nil; return true }
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                        EventHotKeyID(signature: 0x43414254, id: command.rawValue),
                                        GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            errorKeys[command] = "shortcuts.unavailable"
            return false
        }
        if let previous = references[command] { UnregisterEventHotKey(previous) }
        references[command] = reference; values[command] = shortcut; errorKeys[command] = nil
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut.\(command.rawValue)")
        return true
    }

    func suspendRecordingHotkeys() {
        references.values.forEach { UnregisterEventHotKey($0) }; references = [:]
    }
    func resumeRecordingHotkeys() {
        for command in CabinetCommand.allCases { _ = set(values[command] ?? command.defaultShortcut, for: command) }
    }
    func stop() {
        suspendRecordingHotkeys()
        if let handler { RemoveEventHandler(handler) }; handler = nil
    }
}
