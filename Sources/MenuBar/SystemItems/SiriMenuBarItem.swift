import Foundation

/// This verified SystemUIServer item has its own persistent switch. Other siblings (VPN,
/// Time Machine, anonymous extras) remain independent and must never inherit this capability.
enum SiriMenuBarItem {
    // Preserve the existing saved key; the AX element itself can change after each show.
    static let selectionKey = "com.apple.systemuiserver:label:Siri"

    static func matches(owner: String, title: String) -> Bool {
        owner.lowercased() == "com.apple.systemuiserver"
            && title.caseInsensitiveCompare("Siri") == .orderedSame
    }

    static func identifies(_ item: MenuBarItem) -> Bool {
        item.bundleID.lowercased() == "com.apple.systemuiserver"
            && item.selectionKey == selectionKey
    }
}
