import AppKit

/// A nonactivating panel keeps the tray available without taking over the current app.
@MainActor final class CabinetTrayPanel: NSPanel {
    var onKeyDown: ((NSEvent) -> Bool)?
    var onInteraction: (() -> Void)?
    /// After the release reached its view, so a drag that lost its view still ends.
    var onMouseUp: (() -> Void)?
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        hidesOnDeactivate = false; isReleasedWhenClosed = false; isMovable = false
        isExcludedFromWindowsMenu = true; worksWhenModal = true; animationBehavior = .none
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
        // A keyboard-opened panel can appear under the pointer without any user interaction.
        switch event.type {
        case .keyDown where event.keyCode != 53:
            onInteraction?()
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel:
            onInteraction?()
        default: break
        }
        if event.type == .keyDown, onKeyDown?(event) == true { return }
        super.sendEvent(event)
        if event.type == .leftMouseUp { onMouseUp?() }
    }
}
