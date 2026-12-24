import AppKit
import Observation
import SwiftUI

/// Practice uses example rows, never the user's applied menu bar configuration.
@MainActor @Observable
final class CabinetTutorial {
    enum Step: Int, CaseIterable { case permissions, tray, rows, numbers }
    enum Transition { case manual, automatic }
    private(set) var step = Step.permissions
    private(set) var row = 0
    private(set) var trayOpen = false
    private(set) var practiced = Set<CabinetCommand>()
    private(set) var practicedRows = Set<Int>()
    private var numberShortcutCount = 3
    private(set) var pageVisible = true
    private(set) var transition: Transition?
    var isTransitioning: Bool { transition != nil }
    @ObservationIgnored private var navigationTask: Task<Void, Never>?
    private(set) var focusedCommand = CabinetCommand.openTray
    private(set) var focusedExampleRow = 1
    private(set) var keyPressSequence = 0

    static func claimFirstPresentation(defaults: UserDefaults = .standard) -> Bool {
        let key = "tutorialPresented"
        guard !defaults.bool(forKey: key) else { return false }
        defaults.set(true, forKey: key)
        return true
    }

    var completedStep: Bool {
        switch step {
        case .permissions: false
        case .tray: practiced.contains(.openTray)
        case .rows: practiced.contains(.nextRow) && practiced.contains(.previousRow)
        case .numbers: numberShortcutCount > 0 && (0..<numberShortcutCount).allSatisfy(practicedRows.contains)
        }
    }

    @discardableResult func perform(_ command: CabinetCommand, keyboard: Bool = true) -> Bool {
        switch command {
        case .openSettings: return false
        case _ where step == .permissions || isTransitioning: return true
        case .openTray:
            trayOpen.toggle()
            guard step == .tray else { return true }
        case .nextRow, .previousRow:
            select(row + (command == .nextRow ? 1 : -1))
            guard step == .rows else { return true }
        }
        focusedCommand = command
        guard keyboard else { return true }
        keyPressSequence += 1
        guard !completedStep, command != .openTray || trayOpen else { return true }
        practiced.insert(command)
        if completedStep { advance(.automatic) }
        return true
    }

    func select(_ index: Int) { row = (index % 3 + 3) % 3 }
    func jump(_ index: Int, keyboard: Bool = true) {
        guard step != .permissions, !isTransitioning, (0..<3).contains(index) else { return }
        select(index)
        guard step == .numbers else { return }
        focusedExampleRow = index
        guard keyboard else { return }
        practicedRows.insert(index)
        keyPressSequence += 1
    }
    func setNumberShortcutCount(_ count: Int) { numberShortcutCount = min(3, max(0, count)) }

    func advance(_ transition: Transition? = nil) {
        guard let next = Step(rawValue: step.rawValue + 1) else { return }
        navigate(to: next, transition: transition)
    }
    func back(_ transition: Transition? = nil) {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        navigate(to: previous, transition: transition)
    }
    fileprivate func cancelNavigation() {
        navigationTask?.cancel()
        navigationTask = nil
        transition = nil
        pageVisible = true
    }
    private func navigate(to destination: Step, transition: Transition?) {
        guard let transition else { move(to: destination); return }
        cancelNavigation()
        let source = step
        let fade = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        self.transition = transition
        navigationTask = Task { [weak self] in
            do {
                if transition == .automatic { try await Task.sleep(for: .seconds(1)) }
                guard let self, self.step == source, !Task.isCancelled else { return }
                if fade {
                    self.pageVisible = false
                    try await Task.sleep(for: .milliseconds(100))
                }
                try Task.checkCancellation()
                self.navigationTask = nil
                self.move(to: destination)
            } catch {
                // A new step or a window losing focus cancels the pending transition.
            }
        }
    }
    private func move(to step: Step) {
        cancelNavigation()
        self.step = step
        focusedCommand = step == .rows ? .nextRow : .openTray
        // Row navigation works directly in the menu bar, without opening the tray first.
        trayOpen = false
    }
}

@MainActor
final class CabinetTutorialWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var practice = CabinetTutorial()

    var isPresentingAccess: Bool { window != nil && practice.step == .permissions }
    private var isPracticing: Bool { window?.isVisible == true && window?.isKeyWindow == true }
    func refreshTitle() { window?.title = L10n.text("tutorial.title") }

    func show(model: CabinetModel, openSettings: @escaping (CabinetPage) -> Void) {
        if let window {
            if window.isVisible { NSApp.activate(); window.makeKeyAndOrderFront(nil) }
            return
        }
        model.refreshPermission()
        let height = NSScreen.main?.visibleFrame.height ?? 800
        let size = NSSize(width: 740, height: min(740, height - 44))
        let panel = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = L10n.text("tutorial.title")
        panel.minSize = NSSize(width: 650, height: 560)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: CabinetTutorialView(practice: practice, model: model,
            authorize: { [weak self] in self?.requestAccess(model) },
            close: { [weak panel] in panel?.close() },
            finish: { [weak panel] in panel?.close(); openSettings(.menuBar) },
            openShortcuts: { [weak panel] in panel?.close(); openSettings(.shortcuts) }))
        host.sizingOptions = []
        panel.contentView = host
        window = panel
        panel.center()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func requestAccess(_ model: CabinetModel) {
        guard let window else { return }
        model.requestAccess(from: window) { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            window.orderFrontRegardless()
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            if model.accessibilityGranted, self.practice.step == .permissions {
                self.practice.advance(.automatic)
            }
        }
    }

    /// Consume only actions addressed to the active tutorial, not background global shortcuts.
    func handle(_ command: CabinetCommand) -> Bool {
        isPracticing && practice.perform(command)
    }

    func handleRow(_ index: Int) -> Bool {
        guard isPracticing else { return false }
        practice.jump(index)
        return true
    }

    func windowDidResignKey(_ notification: Notification) { practice.cancelNavigation() }
    func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        practice.cancelNavigation()
        practice = CabinetTutorial()
        self.window = nil
    }
}
