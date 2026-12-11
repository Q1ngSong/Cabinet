import Foundation

/// Discover legacy extras by their registered bundle IDs. Time Machine's AX node has no
/// name/identifier on macOS 27, so anonymous AX nodes must never authorize its control.
enum NativeMenuExtraInventory {
    static func read() -> [NativeMenuExtra: NativeMenuExtraAPI.Reading] {
        Dictionary(uniqueKeysWithValues: NativeMenuExtra.allCases.map { ($0, NativeMenuExtraAPI.read($0)) })
    }

    static func include(in snapshot: NativeMenuBarSnapshot, host: NativeMenuBarInventory.Owner?,
                        readings: [NativeMenuExtra: NativeMenuExtraAPI.Reading]) -> NativeMenuBarSnapshot {
        guard let host, let bundle = host.bundleID, bundle.lowercased() == "com.apple.systemuiserver" else { return snapshot }
        var result = snapshot
        let present = NativeMenuExtra.allCases.filter { readings[$0]?.visible == true }
        // Replace an uneditable, unnamed shell only when there is one such shell and the
        // named Time Machine entry is independently confirmed. Its AX identity is never
        // carried into the named entry or used as the destination of a visibility request.
        let anonymous = snapshot.items.filter { $0.bundleID == bundle && $0.selectionKey.hasPrefix("session:")
            && ($0.title.isEmpty || $0.title.caseInsensitiveCompare(host.name) == .orderedSame) }
        result.items.removeAll { item in
            guard item.bundleID == bundle else { return false }
            if present.contains(.vpn), item.title.caseInsensitiveCompare("VPN") == .orderedSame { return true }
            if present.contains(.timeMachine) {
                if item.systemIdentifier == NativeMenuExtra.timeMachine.identifier { return true }
                if ["Time Machine", "TimeMachine"].contains(item.title) { return true }
                if anonymous.count == 1 && item.id == anonymous[0].id { return true }
            }
            return false
        }
        for extra in present {
            let item = MenuBarItem(id: "menu-extra:\(host.pid):" + extra.identifier, title: extra.title,
                bundleID: bundle, frame: .zero, selectionKey: extra.selectionKey, isVisible: false,
                canMove: true, systemIdentifier: extra.identifier)
            result.items.append(item)
        }
        for extra in NativeMenuExtra.allCases where readings[extra]?.visible == nil {
            if let reading = readings[extra] {
                result.diagnostics.append("\(extra.title): menu-extra query failed (OSStatus \(reading.status)).")
            }
        }
        return result
    }
}
