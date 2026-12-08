import CoreGraphics

/// A locked console session can retain its visibility state; another or unknown session cannot.
/// The locked key is undocumented and absent while the screen is unlocked.
enum ScreenLock {
    enum State { case active, locked, unavailable }

    static func state() -> State { state(from: CGSessionCopyCurrentDictionary() as? [String: Any]) }

    static func state(from session: [String: Any]?) -> State {
        guard let session, session[kCGSessionOnConsoleKey as String] as? Bool == true else { return .unavailable }
        return session["CGSSessionScreenIsLocked"] as? Bool == true ? .locked : .active
    }
}
