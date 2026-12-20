import AppKit
import Observation

/// Hosts the native tray with window-local keyboard navigation.
@MainActor final class CabinetTray: NSObject, NSWindowDelegate {
    private let panel = CabinetTrayPanel()
    let view = MenuBarRowsView(frame: .zero)
    private let animation = MenuBarTrayAnimation()
    private let model: CabinetModel
    private var anchor: CGRect?
    private var isCornerAnchored = false
    private var displayedRow: Int?
    /// The click outside the tray that last dismissed it by taking focus.
    private var focusLossClick: Int?
    private var observationRevision = 0
    private let ghost = MenuBarDragGhost()
    private let barHighlight = MenuBarDropHighlight()
    private lazy var capture = MenuBarDragCapture { [weak self] in self?.menuBarDragChanged($0) }
    /// One icon in flight, from the menu bar or from a row, and where it goes back to.
    private struct Drag {
        let item: MenuBarItem
        let source: MenuBarTrayDrop.Source
        let home: CGRect
        let rowAtPress: Int?
        let rowsAtPress: MenuBarRows
    }
    private var drag: Drag?
    private var lookup: Task<Void, Never>?
    private var pendingDrag: (signal: MenuBarDragGate.Signal, target: MenuBarTrayDrop.Target)?
    private var bars: [CGRect] = []
    /// Rows a drop or ⊖ changed, shown at once. Applying them rescans the menu bar and Settings reads
    /// them back afterwards; showing the applied rows meanwhile would put the icon back in its old row.
    private var shownRows: MenuBarRows?
    /// Tray changes the navigator has not finished applying.
    private var applying = 0
    private let dragLog = DiagnosticLog("trayDrag")
    /// Set while the panel only plays its closing animation; it can be reopened from there.
    private var closing = false
    var isVisible: Bool { panel.isVisible && !closing }

    init(model: CabinetModel, openSettings: @escaping () -> Void,
         navigate: @escaping (MenuBarRowNavigator.Action) -> Void) {
        self.model = model
        super.init()
        panel.contentView = MenuBarTrayContainerView(tray: view); panel.delegate = self
        panel.onInteraction = { [weak animation] in animation?.finish() }
        panel.onKeyDown = { [weak self] in
            guard let self, !self.closing else { return false }
            return self.view.handleKey($0)
        }
        view.onSelectRow = { navigate(.select($0)) }
        view.onDragIcon = { [weak self] in self?.rowDragChanged(row: $0, item: $1, slot: $2, $3) }
        view.onRemoveIcon = { [weak self] in self?.remove($1, from: $0) }
        panel.onMouseUp = { [weak self] in self?.endOrphanedRowDrag() }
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
            workspace.addObserver(self, selector: #selector(dismissImmediately), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(cancelAnimation),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(dismissImmediately),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func toggle(at button: NSStatusBarButton?, isClick: Bool) {
        if isVisible { dismiss(); return }
        guard let anchor = Self.anchor(for: button, isClick: isClick) else { return }
        self.anchor = anchor
        isCornerAnchored = button?.window == nil
        model.trayVisible = true; model.refreshPermission()
        update()
        closing = false; panel.ignoresMouseEvents = false
        // Hide the live tray before the panel is ordered in, so its first frame is already the animation.
        animation.run(.opening, view: view, source: Self.animationSource(for: anchor), effect: model.trayAnimationEffect,
                      duration: model.trayAnimationDuration)
        panel.makeKeyAndOrderFront(nil); panel.makeFirstResponder(view)
        bars = MenuBarDragGate.currentMenuBars()
        capture.start(bars: bars)
    }

    /// Settings preview: opens a closed tray and closes an open one, each with its animation.
    func preview(at button: NSStatusBarButton?) {
        let event = NSApp.currentEvent
        // The press on Preview already took focus from the open tray, which is now playing its closing.
        if let click = focusLossClick, event?.type == .leftMouseUp, event?.eventNumber == click {
            focusLossClick = nil
            return
        }
        toggle(at: button, isClick: false)
    }

    @objc private func cancelAnimation() { animation.finish() }

    @objc func dismiss() { hide(animated: true) }
    @objc private func dismissImmediately() { hide(animated: false) }

    private func hide(animated: Bool) {
        capture.stop(); endDrag(settle: nil); view.setEditing(false)
        observationRevision += 1
        model.trayVisible = false
        // Another animated request while closing lets that closing play out.
        guard panel.isVisible, !(closing && animated) else { return }
        view.finishSelectionAnimation()
        // The closing tray stays in its window until the animation ends; clicks pass through to what is below.
        closing = true; panel.ignoresMouseEvents = true
        animation.run(.closing, view: view, source: anchor.map(Self.animationSource) ?? .zero,
                      effect: animated && anchor != nil ? model.trayAnimationEffect : .none,
                      duration: model.trayAnimationDuration) { [weak self] in
            guard let self else { return }
            self.panel.orderOut(nil); self.closing = false; self.panel.ignoresMouseEvents = false
        }
    }

    func stop() {
        dismissImmediately()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    func windowDidResignKey(_ notification: Notification) {
        guard model.trayVisible else { return }
        let event = NSApp.currentEvent
        focusLossClick = event?.type == .leftMouseDown ? event?.eventNumber : nil
        dismiss()
    }

    // MARK: Dragging icons between the menu bar and rows

    func menuBarDragChanged(_ signal: MenuBarDragGate.Signal) {
        guard isVisible else { endDrag(settle: nil); return }
        switch signal {
        case .began(let point):
            endDrag(settle: nil)
            resolveMenuBarPress(at: point)
        case .moved(let point, _), .ended(let point, _):
            // A fast gesture can finish before the fresh locations arrive. Keep just its last event.
            if lookup != nil {
                pendingDrag = (signal, target(at: point))
            } else {
                dragChanged(signal)
            }
        case .cancelled:
            endDrag(settle: .returnHome)
        }
    }

    private func resolveMenuBarPress(at point: CGPoint) {
        // Cabinet owns these buttons. Resolve them before waiting for other apps' AX frames.
        if let item = customItem(at: point) {
            begin(item, source: .menuBar, home: ScreenSpace.appKit(item.frame), at: point)
            return
        }
        let row = currentRow, rows = model.service.rowConfiguration
        lookup = Task { [weak self, service = model.service] in
            let items = await service.itemsForDrag()
            guard let self, !Task.isCancelled else { return }
            let latest = pendingDrag
            lookup = nil; pendingDrag = nil
            guard isVisible, row == currentRow, rows == service.rowConfiguration,
                  customItem(at: point) == nil else { return }
            if let latest, case .ended(let end, _) = latest.signal, latest.target != target(at: end) { return }
            guard let item = MenuBarTrayDrop.item(at: point, in: items, onBar: service.isAllowedOnBar) else {
                view.flashNote(L10n.text("tray.drag.unknown"))
                return
            }
            begin(item, source: .menuBar, home: ScreenSpace.appKit(item.frame), at: point)
            if let latest { dragChanged(latest.signal) }
        }
    }

    private func customItem(at point: CGPoint) -> MenuBarItem? {
        model.customItems.buttons.item(at: point)
    }

    private func rowDragChanged(row: Int, item: MenuBarItem, slot: CGRect, _ signal: MenuBarDragGate.Signal) {
        guard isVisible else { endDrag(settle: nil); return }
        guard case .began(let point) = signal else { dragChanged(signal); return }
        endDrag(settle: nil)
        bars = MenuBarDragGate.currentMenuBars()
        begin(item, source: .row(row), home: slot, at: point)
        view.fadeDragSource(row: row, id: item.id)
    }

    private func begin(_ item: MenuBarItem, source: MenuBarTrayDrop.Source, home: CGRect, at point: CGPoint) {
        drag = Drag(item: item, source: source, home: home,
                    rowAtPress: currentRow, rowsAtPress: shownRows ?? model.service.rowConfiguration)
        let artwork = model.editor.image(for: item, includeFallback: true)
        ghost.show(artwork, appearance: model.nativeAppearance, at: point)
        track(point, copy: false)
    }

    private func dragChanged(_ signal: MenuBarDragGate.Signal) {
        switch signal {
        case .began: break
        case .moved(let point, let copy):
            track(point, copy: copy)
        case .ended(let point, let copy):
            guard let drag else { return }
            if drag.item.isCustom && !customSourceIsCurrent(drag) {
                endDrag(settle: .returnHome)
                return
            }
            let plan = dropPlan(at: point, copy: copy)
            if let rows = plan.rows {
                endDrag(settle: .land)
                apply(rows)
            } else {
                endDrag(settle: .returnHome)
            }
        case .cancelled:
            endDrag(settle: .returnHome)
        }
    }

    /// A row drag whose icon view went away never hears its release.
    private func endOrphanedRowDrag() {
        guard let drag, case .row = drag.source else { return }
        dragLog.note("row drag lost its release")
        endDrag(settle: .returnHome)
    }

    private func target(at point: CGPoint) -> MenuBarTrayDrop.Target {
        if let row = view.row(atScreen: ScreenSpace.appKit(point)) { return .row(row) }
        return bars.contains { $0.contains(point) } ? .menuBar : .none
    }

    // A shortcut can be deleted or its physical button reused while the pointer is down.
    private func customSourceIsCurrent(_ drag: Drag) -> Bool {
        let rows = shownRows ?? model.service.rowConfiguration
        guard drag.rowAtPress == currentRow, drag.rowsAtPress == rows else { return false }
        let key = drag.item.selectionKey
        switch drag.source {
        case .row(let origin):
            return rows.contains(key, in: origin) && model.customItems.catalog.entry(key) != nil
        case .menuBar:
            let frame = drag.item.frame
            return customItem(at: CGPoint(x: frame.midX, y: frame.midY))?.selectionKey == key
        }
    }

    private func dropPlan(at point: CGPoint, copy: Bool) -> MenuBarTrayDrop {
        guard let drag else { return .outside }
        let service = model.service
        return MenuBarTrayDrop.plan(key: drag.item.selectionKey, canMove: drag.item.canMove, from: drag.source,
            to: target(at: point), current: currentRow, copy: copy,
            rows: shownRows ?? service.rowConfiguration, editing: model.editor.hasChanges || model.editor.applying)
    }

    private var currentRow: Int? { model.service.visibilityIsSuspended ? nil : model.service.currentRow }

    private func track(_ point: CGPoint, copy: Bool) {
        guard drag != nil else { return }
        let plan = dropPlan(at: point, copy: copy)
        ghost.move(to: point, accepted: plan.accepted || plan.target == .none)
        if plan.target == .menuBar, let bar = bars.first(where: { $0.contains(point) }) {
            barHighlight.show(over: bar, accepted: plan.accepted)
        } else {
            barHighlight.hide()
        }
        view.showDrop(row: plan.row, accepted: plan.accepted, note: plan.note)
    }

    private enum Settle { case land, returnHome }

    /// Accepted drops shrink away where they landed; anything else flies back to where it began.
    private func endDrag(settle: Settle?) {
        lookup?.cancel(); lookup = nil; pendingDrag = nil
        let finished = drag
        drag = nil
        barHighlight.hide()
        view.showDrop(row: nil, accepted: false, note: nil)
        let restore: @MainActor () -> Void = { [weak self] in
            guard let self, drag == nil else { return }
            view.fadeDragSource(row: nil, id: nil)
        }
        switch (settle, finished) {
        case (.land?, _): ghost.land(completion: restore)
        case (.returnHome?, let finished?): ghost.returnHome(to: finished.home, completion: restore)
        default: ghost.hide(); restore()
        }
    }

    /// ⊖ while editing. An icon left in no row stays in the menu bar, as Cabinet treats it everywhere.
    private func remove(_ item: MenuBarItem, from row: Int) {
        guard !(model.editor.hasChanges || model.editor.applying) else {
            view.flashNote(L10n.text("tray.drag.pendingEdits")); return
        }
        let rows = shownRows ?? model.service.rowConfiguration
        guard let removal = MenuBarTrayDrop.removal(key: item.selectionKey, from: row, rows: rows) else { return }
        apply(removal.rows)
        view.flashNote(L10n.text(removal.alwaysVisible ? "tray.edit.alwaysVisible" : "tray.edit.removed",
                                 rows.title(for: row)))
    }

    /// The same path as Apply in Settings: rows change only if nothing replaced them meanwhile.
    /// A change made before the previous one finished builds on the rows the tray already shows.
    private func apply(_ rows: MenuBarRows) {
        let baseline = shownRows ?? model.service.rowConfiguration
        let task = model.navigator.configureRows(rows, replacing: baseline)
        shownRows = rows; applying += 1
        if isVisible { update() }
        Task { [weak self] in
            let applied = await task.value
            guard let self else { return }
            applying -= 1
            if !applied { shownRows = nil }
            if isVisible { update() }
            guard !applied, isVisible, drag == nil else { return }
            view.flashNote(L10n.text("tray.drag.failed"))
        }
    }

    private func update() {
        observationRevision += 1
        let revision = observationRevision
        withObservationTracking {
            // Read outside the condition so a later change to Settings' rows still refreshes the tray.
            let applied = model.editor.baseline
            if shownRows != nil, applying == 0, applied == model.service.rowConfiguration { shownRows = nil }
            let content = model.trayContent(showing: shownRows)
            _ = model.language
            let current = content.selectedRow
            // Inventory refreshes update behind the snapshot; a new row must respond immediately.
            if displayedRow != current { animation.finish(); displayedRow = current }
            panel.appearance = model.nativeAppearance
            panel.setAccessibilityLabel(AppIdentity.displayName)
            view.show(items: content.items, configuration: content.configuration,
                      current: current,
                      message: model.diagnosticsIssue)
            for item in content.items {
                view.updateIcon(content.images[item.id], name: model.editor.shortName(for: item), for: item.id)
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
        if panel.frame != frame {
            animation.finish()
            panel.setFrame(frame, display: true)
        }
    }

    /// The genie leaves the bottom edge of the icon centred in the anchor's menu bar slot.
    static func animationSource(for anchor: CGRect) -> CGPoint {
        CGPoint(x: anchor.midX, y: max(anchor.minY, anchor.midY - MenuBarIconStyle.menuBarSize / 2))
    }

    static func contentFrame(anchor: CGRect, size: CGSize, bounds: CGRect, isCornerAnchored: Bool) -> CGRect {
        let x = max(bounds.minX + 8, min(anchor.maxX + 10 - size.width, bounds.maxX - size.width - 8))
        return CGRect(x: x, y: max(bounds.minY + 8, anchor.minY - size.height - (isCornerAnchored ? 8 : 3)),
                      width: size.width, height: size.height)
    }
}
