import AppKit
import ApplicationServices

struct FinderFolder {
    private let url: URL
    private let displayName: String

    init(_ url: URL) {
        self.url = url
        displayName = FileManager.default.displayName(atPath: url.path)
    }

    func matches(title: String, document: String?) -> Bool {
        // Finder can omit AXDocument. A known path always takes precedence over a matching title.
        guard let document, !document.isEmpty else {
            return !title.isEmpty && (title == url.lastPathComponent || title == displayName)
        }
        guard let location = URL(string: document), location.isFileURL,
              ["", "localhost"].contains(location.host ?? "") else { return false }
        return location.standardizedFileURL.resolvingSymlinksInPath().path == url.path
    }

    static func window(for url: URL) -> CustomItemAppActions.Window? {
        guard AXIsProcessTrusted() else { return nil }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
        guard apps.count == 1, let finder = apps.first, !finder.isTerminated,
              finder.bundleURL?.path == "/System/Library/CoreServices/Finder.app" else { return nil }
        let folder = FinderFolder(url)
        let pid = finder.processIdentifier
        guard let original = folder.closeButton(pid) else { return nil }
        return .init(title: original.title) {
            guard !finder.isTerminated, finder.processIdentifier == pid, AXIsProcessTrusted(),
                  let current = folder.closeButton(pid), CFEqual(original.button, current.button) else { return false }
            return AXUIElementPerformAction(original.button, kAXPressAction as CFString) == .success
        }
    }

    private func closeButton(_ pid: pid_t) -> (button: AXUIElement, title: String?)? {
        guard pid > 0, let windows = AXRead.attribute(AXRead.application(pid), kAXWindowsAttribute) as? [AXUIElement]
        else { return nil }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(150))
        let attributes = [kAXSubroleAttribute, kAXTitleAttribute, kAXDocumentAttribute]
        var match: AXUIElement?
        for window in windows {
            AXUIElementSetMessagingTimeout(window, AXRead.timeout)
            guard ContinuousClock.now < deadline, let values = try? AXRead.attributes(window, attributes).get()
            else { return nil }
            let document = AXRead.string(values[2]) ?? (values[2] as? URL)?.absoluteString
            guard AXRead.string(values[0]) == kAXStandardWindowSubrole, let title = AXRead.string(values[1]),
                  values[2] == nil || document != nil, matches(title: title, document: document) else { continue }
            guard match == nil else { return nil }
            match = window
        }
        guard let match, Self.canCloseSeparately(match, before: deadline) else { return nil }
        return CustomItemAppActions.closeButton(on: match, pid: pid)
    }

    private static func canCloseSeparately(_ window: AXUIElement, before deadline: ContinuousClock.Instant) -> Bool {
        // The red close button would also close every other tab in this window.
        guard let children = AXRead.children(window, limit: 64), !children.isEmpty else { return false }
        for child in children {
            guard ContinuousClock.now < deadline else { return false }
            AXUIElementSetMessagingTimeout(child, AXRead.timeout)
            guard let role = AXRead.string(AXRead.attribute(child, kAXRoleAttribute)) else { return false }
            if role == kAXSheetRole { return false }
            if role == kAXTabGroupRole {
                guard let tabs = AXRead.attribute(child, kAXTabsAttribute) as? [AXUIElement], tabs.count <= 1
                else { return false }
            }
        }
        return true
    }
}
