import AppKit
import SwiftUI

struct CabinetTutorialView: View {
    @Bindable var practice: CabinetTutorial
    let model: CabinetModel
    let close: () -> Void
    let finish: () -> Void
    let openShortcuts: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sceneKeys = ["tutorial.work", "tutorial.social", "tutorial.create"]
    private let icons = [
        ["terminal", "calendar", "doc.text", "cloud", "magnifyingglass"],
        ["bubble.left.and.bubble.right", "envelope", "music.note", "headphones", "cloud"],
        ["paintbrush.pointed", "photo", "film", "music.note", "cloud"]
    ]
    private var shortcuts: CabinetShortcuts { model.shortcuts }
    private var openTrayLabel: String { shortcuts.shortcut(for: .command(.openTray))?.label ?? "—" }
    private var referenceTray: Bool { practice.step != .tray && !practice.trayOpen }
    private var actions: [CabinetShortcutAction] {
        if practice.step == .numbers { return shortcuts.rows.ids.prefix(3).map(CabinetShortcutAction.row) }
        return (practice.step == .tray ? [.openTray] : [CabinetCommand.previousRow, .nextRow]).map(CabinetShortcutAction.command)
    }
    private var focusedAction: CabinetShortcutAction {
        if practice.step == .numbers, !shortcuts.rows.ids.isEmpty {
            return .row(shortcuts.rows.ids[min(practice.focusedExampleRow, shortcuts.rows.ids.count - 1)])
        }
        return .command(practice.focusedCommand)
    }
    private func actionTitle(_ action: CabinetShortcutAction) -> String {
        switch action {
        case .command(let command): return command.title
        case .row(let id): return L10n.text("tutorial.numberRow", String((shortcuts.rows.ids.firstIndex(of: id) ?? 0) + 1))
        }
    }
    private func focus(_ action: CabinetShortcutAction) {
        switch action {
        case .command(let command): practice.focusedCommand = command
        case .row(let id): practice.focusedExampleRow = shortcuts.rows.ids.firstIndex(of: id) ?? 0
        }
    }
    private func practiced(_ action: CabinetShortcutAction) -> Bool {
        switch action {
        case .command(let command): return practice.practiced.contains(command)
        case .row(let id): return shortcuts.rows.ids.firstIndex(of: id).map { practice.practicedRows.contains($0) } ?? false
        }
    }
    private var titleKey: String {
        switch practice.step {
        case .permissions: "tutorial.permissionTitle"
        case .tray: "tutorial.openTitle"
        case .rows: "tutorial.switchTitle"
        case .numbers: "tutorial.numberTitle"
        }
    }
    private var hintKey: String {
        switch practice.step {
        case .permissions: "tutorial.permissionHint"
        case .tray: "tutorial.openHint"
        case .rows: "tutorial.switchHint"
        case .numbers: "tutorial.numberHint"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(nsImage: AppIdentity.brandImage).resizable().frame(width: 28, height: 28)
                Text(L10n.text("tutorial.title")).font(.headline)
                Spacer()
                Text(L10n.text("tutorial.step", String(practice.step.rawValue + 1)))
                    .font(.callout).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L10n.text(titleKey)).font(.system(size: 25, weight: .semibold))
                        Text(L10n.text(hintKey, openTrayLabel))
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 76, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 10) {
                        Group {
                            if practice.step == .permissions { permissionControls }
                            else { shortcutChoices }
                        }.frame(height: 36, alignment: .leading)
                        ZStack {
                            if practice.step == .permissions { permissionPage }
                            else {
                                CabinetTutorialKeyboard(shortcut: shortcuts.shortcut(for: focusedAction),
                                                        sequence: practice.keyPressSequence)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }.frame(height: 204)
                        Group {
                            if practice.step != .permissions {
                                demonstration.transition(.opacity)
                                practiceFeedback.frame(minHeight: 44, alignment: .topLeading)
                            }
                        }.animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: practice.step)
                    }
                }
                .padding(.vertical, 3)
                .opacity(practice.pageVisible ? 1 : 0)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.1), value: practice.pageVisible)
                .allowsHitTesting(!practice.isTransitioning)
            }.scrollIndicators(.hidden)
            HStack {
                Button(L10n.text("tutorial.later"), action: close).buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                if practice.step != .permissions {
                    Button(L10n.text("tutorial.back")) { practice.back(animated: !reduceMotion) }
                }
                if practice.step == .permissions && !model.accessibilityGranted {
                    Button(L10n.text("tutorial.practiceFirst")) { practice.advance(animated: !reduceMotion) }.buttonStyle(.bordered)
                } else {
                    Button(L10n.text(practice.step == .numbers ? "tutorial.finish" : "tutorial.next")) {
                        if practice.step == .numbers { finish() } else { practice.advance(animated: !reduceMotion) }
                    }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.locale, L10n.locale)
        .onChange(of: shortcuts.rows.ids.count, initial: true) { _, count in practice.setNumberShortcutCount(count) }
        .onDisappear { practice.cancelNavigation() }
        .onExitCommand(perform: close)
    }

    private var permissionControls: some View {
        HStack(spacing: 14) {
            if model.accessibilityGranted {
                Label(L10n.text("tutorial.permissionGranted"), systemImage: "checkmark.circle.fill")
                    .font(.callout).foregroundStyle(.green)
            } else {
                Button(L10n.text("diagnostics.openSettings"), action: model.requestAccess)
                    .buttonStyle(.borderedProminent)
                Button(L10n.text("tutorial.checkPermission"), action: model.refreshPermission).buttonStyle(.link)
            }
        }
    }

    private var permissionPage: some View {
        HStack(spacing: 24) {
            Image(nsImage: AppIdentity.brandImage).resizable().frame(width: 76, height: 76)
                .padding(16).background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.text("diagnostics.accessibility")).font(.title3.weight(.semibold))
                Text(L10n.text("tutorial.permissionPurpose")).font(.callout).foregroundStyle(.secondary)
                if !model.accessibilityGranted {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(["tutorial.permissionOpen", "tutorial.permissionEnable", "tutorial.permissionReturn"].enumerated()), id: \.offset) { index, key in
                            HStack(alignment: .top, spacing: 10) {
                                Text(String(index + 1)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20).background(.primary.opacity(0.06), in: Circle())
                                Text(L10n.text(key)).font(.callout).padding(.top, 1)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                } else {
                    Text(L10n.text("tutorial.permissionReady")).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
    }

    private var shortcutChoices: some View {
        HStack(spacing: 12) {
            ForEach(actions, id: \.self) { action in
                Button { focus(action) } label: {
                    HStack(spacing: 8) {
                        Text(shortcuts.shortcut(for: action)?.label ?? "—")
                            .font(.system(size: 15, weight: .medium, design: .monospaced))
                        Text(actionTitle(action)).font(.callout)
                        if practiced(action) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                .accessibilityLabel(L10n.text("tutorial.practiced"))
                        }
                    }
                    .padding(.horizontal, 11).padding(.vertical, 8)
                    .background(Color.orange.opacity(focusedAction == action ? 0.11 : 0.035),
                                in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(focusedAction == action ? .isSelected : [])
            }
        }
    }

    private var practiceFeedback: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L10n.text(practice.completedStep ? (practice.isTransitioning ? "tutorial.autoNext" : "tutorial.success") : "tutorial.tryKeys"))
                .font(.callout).foregroundStyle(practice.completedStep ? .primary : .secondary)
            Text(L10n.text(practice.step == .tray ? "tutorial.mouseOpen" : "tutorial.mouseSwitch"))
                .font(.caption).foregroundStyle(.secondary)
            if actions.contains(where: { shortcuts.error(for: $0) != nil }) {
                Button(L10n.text("tutorial.shortcutIssue"), action: openShortcuts)
                    .buttonStyle(.link).font(.caption)
            }
        }
    }

    private var demonstration: some View {
        VStack(alignment: .trailing, spacing: 10) {
            HStack {
                Text(L10n.text("tutorial.preview")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(L10n.text("tutorial.pinned")).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                ForEach(icons[practice.row], id: \.self) { icon in
                    Image(systemName: icon).frame(width: 20)
                }
                TutorialMenuBarButton(next: { practice.perform(.nextRow, keyboard: false) },
                                      open: { practice.perform(.openTray, keyboard: false) })
                    .frame(width: 24, height: 24)
                Image(systemName: "wifi")
                Image(systemName: "switch.2")
                Text("09:41").font(.system(size: 12, weight: .medium, design: .monospaced))
            }
            .font(.system(size: 16)).padding(.horizontal, 14).frame(height: 36)
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityElement(children: .contain).accessibilityLabel(L10n.text("tutorial.menuBar"))
            trayStage
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: practice.row)
    }

    private var trayStage: some View {
        GeometryReader { geometry in
            let visible = referenceTray || practice.trayOpen
            ZStack(alignment: .topLeading) {
                Text(L10n.text("tutorial.referenceTray", openTrayLabel))
                    .font(.caption).foregroundStyle(.secondary)
                    .offset(x: 4, y: 9).opacity(referenceTray ? 1 : 0)
                    .accessibilityHidden(!referenceTray)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(L10n.text("tutorial.currentScene", L10n.text(sceneKeys[practice.row]), String(practice.row + 1)))
                        .font(.system(size: 15, weight: .medium))
                    Text(L10n.text("tutorial.trayNotNeeded"))
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: max(0, geometry.size.width - 320), alignment: .trailing)
                .offset(x: 320, y: 22).opacity(referenceTray ? 1 : 0)
                .accessibilityHidden(!referenceTray)
                Text(L10n.text("tutorial.trayPlaceholder"))
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(width: 390, height: 111)
                    .position(x: geometry.size.width - 195, y: 55.5)
                    .opacity(visible ? 0 : 1).accessibilityHidden(visible)
                // Keep one tray alive so changing lessons animates its size and position.
                trayRows
                    .padding(8).frame(width: 390, height: 111)
                    .background(.background.opacity(referenceTray ? 0.5 : 1), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.primary.opacity(0.1))
                        .opacity(referenceTray ? 0 : 1))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.secondary.opacity(0.4),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])).opacity(referenceTray ? 1 : 0))
                    .scaleEffect(referenceTray ? 0.76 : visible ? 1 : 0.92)
                    .position(x: referenceTray ? 148.2 : geometry.size.width - 195,
                              y: referenceTray ? 84 : 55.5)
                    .opacity(visible ? 1 : 0)
                    .allowsHitTesting(visible && !referenceTray)
                    .accessibilityElement(children: referenceTray ? .ignore : .contain)
                    .accessibilityLabel(L10n.text(referenceTray ? "tutorial.referenceTray" : "tutorial.openTitle", openTrayLabel))
                    .accessibilityValue(referenceTray ? L10n.text(sceneKeys[practice.row]) : "")
                    .accessibilityHidden(!visible)
            }
        }
        .frame(height: 132)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: practice.step)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: practice.trayOpen)
    }

    private var trayRows: some View {
        VStack(spacing: 4) {
            ForEach(0..<3) { index in
                Button { practice.select(index) } label: {
                    HStack(spacing: 12) {
                        Text(String(index + 1)).monospacedDigit().foregroundStyle(.secondary)
                        Text(L10n.text(sceneKeys[index])).frame(width: 65, alignment: .leading)
                        Spacer(minLength: 0)
                        ForEach(icons[index], id: \.self) { icon in
                            Image(systemName: icon).frame(width: 18)
                        }
                        if shortcuts.rows.ids.indices.contains(index),
                           let binding = shortcuts.shortcut(for: .row(shortcuts.rows.ids[index])) {
                            Text(binding.label).font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 12)).padding(.horizontal, 12).frame(height: 29)
                    .background(Color.accentColor.opacity(practice.row == index ? 0.14 : 0),
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(L10n.text(sceneKeys[index]))
                    .accessibilityAddTraits(practice.row == index ? .isSelected : [])
            }
        }
    }
}

/// Match the actual status item's left/right mouse-up behavior in the example.
private struct TutorialMenuBarButton: NSViewRepresentable {
    let next: () -> Void
    let open: () -> Void
    func makeNSView(context: Context) -> DemoButton {
        let button = DemoButton()
        button.isBordered = false; button.image = AppIdentity.brandImage
        button.imageScaling = .scaleProportionallyDown
        button.target = button; button.action = #selector(DemoButton.clicked)
        button.sendAction(on: .leftMouseUp)
        return button
    }
    func updateNSView(_ button: DemoButton, context: Context) {
        button.next = next; button.open = open
        button.setAccessibilityLabel(L10n.text("app.name"))
        button.toolTip = L10n.text("app.statusHint")
    }
    final class DemoButton: NSButton {
        var next: () -> Void = {}
        var open: () -> Void = {}
        @objc func clicked() {
            if NSApp.currentEvent?.modifierFlags.contains(.control) == true { open() } else { next() }
        }
        override func rightMouseDown(with event: NSEvent) {}
        override func rightMouseUp(with event: NSEvent) { open() }
    }
}
