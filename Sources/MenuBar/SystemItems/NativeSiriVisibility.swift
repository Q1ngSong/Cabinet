import AppKit
import Darwin
import ObjectiveC.runtime

/// Controls only Siri's original menu icon. It never disables Siri or restricts SystemUIServer.
@MainActor
final class NativeSiriVisibility: RestorableSystemItemVisibility {
    static let shared = NativeSiriVisibility(hooks: liveHooks,
        workspaceNotifications: NSWorkspace.shared.notificationCenter)
    nonisolated static let recoveryKey = "cabinet.menuBar.siriOriginalVisibility"

    init(hooks: Hooks, notifications: NotificationCenter = .default,
         workspaceNotifications: NotificationCenter? = nil, attempts: Int = 12) {
        super.init(name: "Siri menu icon", hooks: hooks, notifications: notifications,
                   workspaceNotifications: workspaceNotifications, attempts: attempts)
    }

    private static var liveHooks: Hooks {
        let preferences = SiriPreferences()
        let journal = SystemItemRecoveryRecord(key: recoveryKey)
        return Hooks(available: { preferences != nil },
                     readVisible: { preferences?.visible },
                     postVisible: { preferences?.setVisible($0) },
                     loadOriginal: journal.load, saveOriginal: journal.save,
                     wait: { try? await Task.sleep(for: .milliseconds(100)) },
                     isHostLaunch: { note in
                         (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                             .bundleIdentifier?.lowercased() == "com.apple.systemuiserver"
                     })
    }
}

/// macOS 27 SiriFoundation's persistent status-menu switch. Private ABI is checked before use;
/// a void setter is only a request: RestorableSystemItemVisibility confirms it by reading back.
@MainActor
private final class SiriPreferences {
    private typealias Getter = @convention(c) (AnyObject, Selector) -> Bool
    private typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
    // Keep the framework loaded for the lifetime of the cached implementation pointers.
    private static let library = dlopen(
        "/System/Library/PrivateFrameworks/SiriFoundation.framework/SiriFoundation", RTLD_NOW | RTLD_LOCAL)
    private let object: NSObject
    private let get = NSSelectorFromString("isStatusMenuVisible")
    private let set = NSSelectorFromString("setStatusMenuVisible:")
    private let getter: Getter
    private let setter: Setter

    init?() {
        let factory = NSSelectorFromString("sharedUserDefaultsController")
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27,
              Self.library != nil, let type = NSClassFromString("SRFUserDefaultsController") as? NSObject.Type,
              Self.matches(class_getClassMethod(type, factory), result: "@", arguments: ["@", ":"]),
              Self.matches(class_getInstanceMethod(type, get), result: "B", arguments: ["@", ":"]),
              Self.matches(class_getInstanceMethod(type, set), result: "v", arguments: ["@", ":", "B"]),
              let object = type.perform(factory)?.takeUnretainedValue() as? NSObject,
              object.responds(to: get), object.responds(to: set) else { return nil }
        self.object = object
        getter = unsafeBitCast(object.method(for: get), to: Getter.self)
        setter = unsafeBitCast(object.method(for: set), to: Setter.self)
    }

    var visible: Bool { getter(object, get) }
    func setVisible(_ visible: Bool) { setter(object, set, visible) }

    private static func matches(_ method: Method?, result: String, arguments: [String]) -> Bool {
        guard let method, method_getNumberOfArguments(method) == arguments.count else { return false }
        let returnType = method_copyReturnType(method)
        defer { free(returnType) }
        guard String(cString: returnType) == result else { return false }
        for (index, expected) in arguments.enumerated() {
            guard let type = method_copyArgumentType(method, UInt32(index)) else { return false }
            defer { free(type) }
            guard String(cString: type) == expected else { return false }
        }
        return true
    }
}
