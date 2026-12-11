import AppKit
import Observation
import SwiftUI

/// Practice uses example rows, never the user's applied menu bar configuration.
@MainActor @Observable
final class CabinetTutorial {
    enum Step: Int, CaseIterable { case permissions, tray, rows, numbers }
    private(set) var step = Step.permissions
    private(set) var row = 0
    private(set) var trayOpen = false
    private(set) var practiced = Set<CabinetCommand>()
    private(set) var practicedRows = Set<Int>()
    var jumpedWithKeyboard: Bool { !practicedRows.isEmpty }
    private(set) var numberShortcutCount = 3
    private(set) var pageVisible = true
    private(set) var isTransitioning = false
    @ObservationIgnored private var navigationTask: Task<Void, Never>?
    var focusedCommand = CabinetCommand.openTray
    var focusedExampleRow = 1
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
        guard command != .openSettings else { return false }
        guard step != .permissions, !isTransitioning else { return true }
        let wasCompleted = completedStep
        switch command {
        case .openTray:
            trayOpen.toggle()
            if keyboard, trayOpen, step == .tray { practiced.insert(command) }
        case .nextRow, .previousRow:
            select(row + (command == .nextRow ? 1 : -1))
            if keyboard, step == .rows { practiced.insert(command) }
        case .openSettings: return false
        }
        if command == .openTray && step == .tray || command != .openTray && step == .rows {
            focusedCommand = command
            if keyboard {
                keyPressSequence += 1
                if !wasCompleted, completedStep, let next = Step(rawValue: step.rawValue + 1) {
                    queueMove(to: next, delay: .seconds(1))
                }
            }
        }
        return true
    }

    func select(_ index: Int) { row = (index % 3 + 3) % 3 }
    func jump(_ index: Int) {
        guard step != .permissions, !isTransitioning, (0..<3).contains(index) else { return }
        select(index)
        if step == .numbers {
            practicedRows.insert(index)
            focusedExampleRow = index
            keyPressSequence += 1
        }
    }
    func setNumberShortcutCount(_ count: Int) { numberShortcutCount = min(3, max(0, count)) }

    func advance(animated: Bool = false) {
        guard let next = Step(rawValue: step.rawValue + 1) else { return }
        navigate(to: next, animated: animated)
    }
    func back(animated: Bool = false) {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        navigate(to: previous, animated: animated)
    }
    func cancelNavigation() {
        navigationTask?.cancel()
        navigationTask = nil
        isTransitioning = false
        pageVisible = true
    }
    private func navigate(to step: Step, animated: Bool) {
        if animated { queueMove(to: step, delay: .zero) }
        else { move(to: step) }
    }
    private func queueMove(to destination: Step, delay: Duration) {
        cancelNavigation()
        let source = step
        let fade = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        isTransitioning = true
        navigationTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                guard let self, self.step == source else { return }
                if fade {
                    self.pageVisible = false
                    try await Task.sleep(for: .milliseconds(100))
                }
                try Task.checkCancellation()
                self.navigationTask = nil
                self.move(to: destination)
            } catch is CancellationError {
                // Manual navigation, closing or leaving the window cancels this transition.
            } catch {}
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
    private(set) var practice = CabinetTutorial()

    var isPracticing: Bool { window?.isVisible == true && window?.isKeyWindow == true }
    func refreshTitle() { window?.title = L10n.text("tutorial.title") }

    func show(model: CabinetModel, openSettings: @escaping (CabinetPage) -> Void) {
        if let window, window.isVisible {
            NSApp.activate(); window.makeKeyAndOrderFront(nil); return
        }
        practice = CabinetTutorial()
        model.refreshPermission()
        let size = NSSize(width: 740, height: min(740, (NSScreen.main?.visibleFrame.height ?? 800) - 44))
        let panel = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = L10n.text("tutorial.title")
        panel.minSize = NSSize(width: 650, height: 560)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CabinetTutorialView(practice: practice, model: model,
            close: { [weak panel] in panel?.close() },
            finish: { [weak panel] in panel?.close(); openSettings(.menuBar) },
            openShortcuts: { [weak panel] in panel?.close(); openSettings(.shortcuts) }))
        window = panel
        panel.center(); NSApp.activate(); panel.makeKeyAndOrderFront(nil)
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
    func windowWillClose(_ notification: Notification) { practice.cancelNavigation() }
}
