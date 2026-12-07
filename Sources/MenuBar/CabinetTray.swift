import AppKit
import Observation

/// Hosts the native tray with window-local keyboard navigation.
@MainActor final class CabinetTray: NSObject, NSWindowDelegate {
    private let panel = CabinetTrayPanel()
    private let view = MenuBarRowsView(frame: .zero)
    private let model: CabinetModel
    private var anchor: CGRect?
    private var isCornerAnchored = false
    private var observationRevision = 0
    var isVisible: Bool { panel.isVisible }

    init(model: CabinetModel, openSettings: @escaping () -> Void,
         navigate: @escaping (MenuBarRowNavigator.Action) -> Void) {
        self.model = model
        super.init()
        panel.contentView = MenuBarTrayContainerView(tray: view); panel.delegate = self
        panel.onKeyDown = { [weak view] in view?.handleKey($0) ?? false }
        view.onSelectRow = { navigate(.select($0)) }
        view.onCycleRow = { navigate(.cycle($0)) }
        view.onReset = { navigate(.showAll) }
        view.onDismiss = { [weak self] in self?.dismiss() }
        view.onOpenSettings = { [weak self] in
            model.page = model.accessibilityGranted ? .menuBar : .diagnostics
            self?.dismiss(); openSettings()
        }
        view.onResize = { [weak self] in self?.position() }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(dismiss), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(dismiss),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func toggle(at button: NSStatusBarButton?, isClick: Bool) {
        if isVisible { dismiss(); return }
        guard let anchor = Self.anchor(for: button, isClick: isClick) else { return }
        self.anchor = anchor
        isCornerAnchored = button?.window == nil
        model.trayVisible = true; model.refreshPermission()
        update()
        panel.makeKeyAndOrderFront(nil); panel.makeFirstResponder(view)
        view.revealSelection()
    }

    @objc func dismiss() {
        observationRevision += 1
        panel.orderOut(nil); model.trayVisible = false
    }

    func stop() {
        dismiss()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    func windowDidResignKey(_ notification: Notification) { if isVisible { dismiss() } }

    private func update() {
        observationRevision += 1
        let revision = observationRevision
        withObservationTracking {
            let editor = model.editor
            let configuration = editor.baseline
            let items = configuration.selectedKeys.sorted().flatMap { editor.rowItems(for: $0) }
            _ = editor.currentRow
            _ = model.language
            panel.appearance = NSAppearance(named: model.appearance == "dark" ? .darkAqua : .aqua)
            panel.setAccessibilityLabel(AppIdentity.displayName)
            view.show(items: items, configuration: configuration,
                      current: editor.visibilityIsSuspended ? -1 : model.service.currentRow,
                      message: model.diagnosticsIssue)
            for item in items {
                view.updateImage(editor.images[item.id] ?? editor.icons.preview(for: item)?.image, for: item.id)
            }
            position(); view.layoutSubtreeIfNeeded(); view.revealSelection()
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isVisible, revision == self.observationRevision else { return }
                self.update()
            }
        }
    }

    /// Secondary-display status scenes may report the primary frame; route the anchor to its screen.
    static func anchor(for button: NSStatusBarButton?, isClick: Bool) -> CGRect? {
        let frame = button?.window?.frame
        let screens = NSScreen.screens
        var pointer = NSEvent.mouseLocation
        if isClick, let location = NSApp.currentEvent?.cgEvent?.location {
            pointer = CGPoint(x: location.x, y: (screens.first?.frame.maxY ?? 0) - location.y)
        }
        let screen = screens.first { $0.frame.contains(pointer) }
        return anchorFrame(button: frame, pointer: pointer, screens: screens.map(\.frame),
            barHeight: max(frame?.height ?? 0, max(NSStatusBar.system.thickness, screen?.safeAreaInsets.top ?? 0)), isClick: isClick)
    }
    static func anchorFrame(button: CGRect?, pointer: CGPoint, screens: [CGRect], barHeight: CGFloat, isClick: Bool) -> CGRect? {
        let source = button.flatMap { button in screens.first { $0.contains(CGPoint(x: button.midX, y: button.midY)) } }
        guard let target = screens.first(where: { $0.contains(pointer) }) ?? source ?? screens.first else { return nil }
        guard let button else {
            return CGRect(x: target.maxX - 24, y: target.maxY - barHeight, width: 24, height: barHeight)
        }
        let width = max(24, button.width)
        let rightInset = source.map { $0.maxX - button.maxX } ?? 8
        let x = isClick ? (button.contains(pointer) ? button.minX : pointer.x - width / 2) : target.maxX - rightInset - width
        return CGRect(x: max(target.minX, min(x, target.maxX - width)), y: target.maxY - barHeight,
                      width: width, height: barHeight)
    }

    private func position() {
        guard let anchor else { return }
        let size = view.preferredSize
        let bounds = NSScreen.screens.first { $0.frame.contains(CGPoint(x: anchor.midX, y: anchor.midY)) }?.frame
            ?? anchor.insetBy(dx: -500, dy: -500)
        let content = Self.contentFrame(anchor: anchor, size: size, bounds: bounds, isCornerAnchored: isCornerAnchored)
        let frame = content.insetBy(dx: -MenuBarTrayContainerView.inset, dy: -MenuBarTrayContainerView.inset)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    static func contentFrame(anchor: CGRect, size: CGSize, bounds: CGRect, isCornerAnchored: Bool) -> CGRect {
        let x = max(bounds.minX + 8, min(anchor.maxX + 10 - size.width, bounds.maxX - size.width - 8))
        return CGRect(x: x, y: max(bounds.minY + 8, anchor.minY - size.height - (isCornerAnchored ? 8 : 3)),
                      width: size.width, height: size.height)
    }
}

/// A nonactivating panel keeps the tray available without taking over the current app.
@MainActor final class CabinetTrayPanel: NSPanel {
    var onKeyDown: ((NSEvent) -> Bool)?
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
        if event.type == .keyDown, onKeyDown?(event) == true { return }
        super.sendEvent(event)
    }
}
