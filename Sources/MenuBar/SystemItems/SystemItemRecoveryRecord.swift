import Foundation

/// Per-icon recovery data lives in Cabinet's domain, never in the system's preference file.
struct SystemItemRecoveryRecord {
    let key: String
    private var domain: CFString { AppIdentity.bundleIdentifier as CFString }

    func load() -> Bool? { Self.readBoolean(key as CFString, domain: domain) }

    func save(_ value: Bool?) -> Bool {
        CFPreferencesSetAppValue(key as CFString, value.map { $0 ? kCFBooleanTrue : kCFBooleanFalse }, domain)
        guard CFPreferencesAppSynchronize(domain) else { return false }
        let saved = CFPreferencesCopyAppValue(key as CFString, domain)
        guard let value else { return saved == nil }
        guard let saved, CFGetTypeID(saved) == CFBooleanGetTypeID() else { return false }
        return (saved as? NSNumber)?.boolValue == value
    }

    static func readBoolean(_ key: CFString, domain: CFString) -> Bool? {
        guard CFPreferencesAppSynchronize(domain), let value = CFPreferencesCopyAppValue(key, domain),
              CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
        return (value as? NSNumber)?.boolValue
    }
}
