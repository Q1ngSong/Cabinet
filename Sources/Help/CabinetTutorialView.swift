import AppKit
import SwiftUI

struct CabinetTutorialView: View {
    let practice: CabinetTutorial
    let model: CabinetModel
    let close: () -> Void
    let finish: () -> Void
    let openShortcuts: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var panel: PanelAppearance { PanelAppearance(material: model.panelMaterial, dark: scheme == .dark) }
    private let scenes: [(titleKey: String, icons: [String])] = [
        ("tutorial.work", ["terminal", "calendar", "doc.text", "cloud", "magnifyingglass"]),
        ("tutorial.social", ["bubble.left.and.bubble.right", "envelope", "music.note", "headphones", "cloud"]),
        ("tutorial.create", ["paintbrush.pointed", "photo", "film", "music.note", "cloud"])
    ]
    private var shortcuts: CabinetShortcuts { model.shortcuts }
    private var openTrayLabel: String { shortcuts.shortcut(for: .command(.openTray))?.label ?? "—" }
    private var focusedAction: CabinetShortcutAction {
        let ids = shortcuts.rows.ids
        if practice.step == .numbers, !ids.isEmpty {
            return .row(ids[min(practice.focusedExampleRow, ids.count - 1)])
        }
        return .command(practice.focusedCommand)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            GeometryReader { room in
                ScrollView {
                    lesson(compact: room.size.height < 565)
                        .frame(minHeight: room.size.height, alignment: .top)
                }
            }
            Divider()
            HStack(spacing: 12) {
                Button(L10n.text("tutorial.later"), action: close).buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                if practice.step != .permissions {
                    Button(L10n.text("tutorial.back")) { practice.back(animated: !reduceMotion) }
                }
                Button(L10n.text(nextTitleKey)) {
                    if practice.step == .numbers { finish() } else { practice.advance(animated: !reduceMotion) }
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }.controlSize(.large)
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
        .background(panel.shell)
        .environment(\.panelMaterial, model.panelMaterial)
        .environment(\.locale, L10n.locale)
        .onChange(of: shortcuts.rows.ids.count, initial: true) { _, count in practice.setNumberShortcutCount(count) }
        .onDisappear { practice.cancelNavigation() }
        .onExitCommand(perform: close)
    }

    private var nextTitleKey: String {
        if practice.step == .permissions && !model.accessibilityGranted { return "tutorial.practiceFirst" }
        return practice.step == .numbers ? "tutorial.finish" : "tutorial.next"
    }

    private var header: some View {
        let steps = CabinetTutorial.Step.allCases
        return HStack(spacing: 10) {
            Image(nsImage: AppIdentity.appIcon).resizable().interpolation(.high)
                .frame(width: 34, height: 34).accessibilityHidden(true)
            Text(L10n.text("tutorial.title")).font(.system(size: 16, weight: .semibold))
            Spacer()
            Text(L10n.text("tutorial.step", String(practice.step.rawValue + 1), String(steps.count)))
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                ForEach(steps, id: \.self) { step in
                    Capsule().fill(step.rawValue <= practice.step.rawValue ? Color.orange : .primary.opacity(0.12))
                        .frame(width: 16, height: 4)
                }
            }.accessibilityHidden(true)
        }
    }

    private func lesson(compact: Bool) -> some View {
        let titleKey: String
        let hint: String
        let actions: [CabinetShortcutAction]
        switch practice.step {
        case .permissions:
            titleKey = "tutorial.permissionTitle"
            hint = L10n.text(model.accessibilityGranted ? "tutorial.permissionReady" : "tutorial.permissionHint")
            actions = []
        case .tray:
            titleKey = "tutorial.openTitle"
            hint = L10n.text(practice.trayOpen ? "tutorial.closeHint" : "tutorial.openHint", openTrayLabel)
            actions = [.command(.openTray)]
        case .rows:
            titleKey = "tutorial.switchTitle"
            hint = L10n.text("tutorial.switchHint")
            actions = [.command(.previousRow), .command(.nextRow)]
        case .numbers:
            titleKey = "tutorial.numberTitle"
            hint = L10n.text("tutorial.numberHint")
            actions = shortcuts.rows.ids.prefix(scenes.count).map(CabinetShortcutAction.row)
        }
        return VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.text(titleKey)).font(.system(size: 25, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text(practice.transition == .automatic ? L10n.text("tutorial.autoNext") : hint)
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: compact ? 0 : 64, alignment: .topLeading)
            VStack(spacing: compact ? 4 : 10) {
                if practice.step == .permissions {
                    permissionPage
                } else {
                    demonstration(compact: compact)
                    HStack(spacing: 12) {
                        shortcutChoices(actions).frame(minWidth: 166, alignment: .leading)
                        CabinetTutorialKeyboard(shortcut: shortcuts.shortcut(for: focusedAction),
                                                sequence: practice.keyPressSequence)
                            .frame(height: compact ? 118 : 222).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .circular))
            .modifier(SidebarSurface(tuning: model.panelTuning))
            if practice.step != .permissions { practiceFeedback(actions) }
        }
        .padding(.vertical, 4)
        .opacity(practice.pageVisible ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.1), value: practice.pageVisible)
        .allowsHitTesting(!practice.isTransitioning)
    }

    private var permissionPage: some View {
        HStack(spacing: 24) {
            Image(nsImage: AppIdentity.appIcon).resizable().interpolation(.high)
                .frame(width: 96, height: 96)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: model.accessibilityGranted ? "checkmark.circle.fill" : "lock.circle.fill")
                        .font(.system(size: 34)).symbolRenderingMode(.palette)
                        .foregroundStyle(.white, model.accessibilityGranted ? Color.green : .blue)
                        .background(.background, in: Circle())
                }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("diagnostics.accessibility")).font(.title3.weight(.semibold))
                Text(L10n.text("tutorial.permissionPurpose")).font(.callout).foregroundStyle(.secondary)
                if model.accessibilityGranted {
                    Label(L10n.text("tutorial.permissionGranted"), systemImage: "checkmark.circle.fill")
                        .font(.callout).foregroundStyle(.green).padding(.top, 4)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        let steps = ["tutorial.permissionOpen", "tutorial.permissionEnable",
                                     "tutorial.permissionReturn"]
                        ForEach(steps.enumerated(), id: \.offset) { index, key in
                            HStack(alignment: .top, spacing: 10) {
                                Text(String(index + 1)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20).background(.primary.opacity(0.06), in: Circle())
                                Text(L10n.text(key)).font(.callout).padding(.top, 1)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    HStack(spacing: 14) {
                        Button(L10n.text("diagnostics.openSettings"), action: model.requestAccess)
                        Button(L10n.text("tutorial.checkPermission"), action: model.refreshPermission)
                            .buttonStyle(.link)
                    }.padding(.top, 4)
                }
            }
        }
        .padding(30)
        .background(Color(nsColor: panel.surface), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.08)))
        .compositingGroup()
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func shortcutChoices(_ actions: [CabinetShortcutAction]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(actions.enumerated(), id: \.element) { index, action in
                switch action {
                case .command(let command):
                    shortcutButton(action, title: command.title, practiced: practice.practiced.contains(command)) {
                        practice.perform(command, keyboard: false)
                    }
                case .row:
                    shortcutButton(action, title: L10n.text("tutorial.numberRow", String(index + 1)),
                                   practiced: practice.practicedRows.contains(index)) {
                        practice.jump(index, keyboard: false)
                    }
                }
            }
        }.fixedSize()
    }

    private func shortcutButton(_ action: CabinetShortcutAction, title: String, practiced: Bool,
                                preview: @escaping () -> Void) -> some View {
        let selected = focusedAction == action
        let shape = RoundedRectangle(cornerRadius: 8)
        return Button(action: preview) {
            HStack(spacing: 8) {
                Text(shortcuts.shortcut(for: action)?.label ?? "—")
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                Text(title).font(.callout)
                if practiced {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel(L10n.text("tutorial.practiced"))
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(.background.opacity(0.8), in: shape)
            .overlay(shape.strokeBorder(selected ? .orange.opacity(0.8) : .primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.text("tutorial.tryKeys"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func practiceFeedback(_ actions: [CabinetShortcutAction]) -> some View {
        let completed = practice.completedStep
        return VStack(alignment: .leading, spacing: 5) {
            Text(L10n.text(completed ? "tutorial.success" : "tutorial.tryKeys"))
                .font(.callout).foregroundStyle(completed ? .primary : .secondary)
            Text(L10n.text(practice.step == .tray ? "tutorial.mouseOpen" : "tutorial.mouseSwitch"))
                .font(.caption).foregroundStyle(.secondary)
            if actions.contains(where: { shortcuts.error(for: $0) != nil }) {
                Button(L10n.text("tutorial.shortcutIssue"), action: openShortcuts)
                    .buttonStyle(.link).font(.caption)
            }
        }
    }

    @ViewBuilder private func demonstration(compact: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text(L10n.text("tutorial.menuBar")).font(.callout.weight(.semibold))
                Spacer(minLength: 0)
                ForEach(scenes[practice.row].icons, id: \.self) { icon in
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
            .background(.background.opacity(0.62))
            .overlay(alignment: .bottom) { Divider() }
            trayStage.frame(height: compact ? 112 : 132)
                .padding(.horizontal, 16).padding(.vertical, compact ? 4 : 8)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: practice.row)
        HStack {
            Text(L10n.text("tutorial.preview"))
            Spacer()
            Text(L10n.text("tutorial.pinned"))
        }
        .font(.caption).foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        Divider().padding(.horizontal, 16)
    }

    private var trayStage: some View {
        GeometryReader { geometry in
            let referenceTray = practice.step != .tray && !practice.trayOpen
            let visible = referenceTray || practice.trayOpen
            let size = CGSize(width: 390, height: 111)
            let scale: CGFloat = referenceTray ? 0.76 : visible ? 1 : 0.92
            let shape = RoundedRectangle(cornerRadius: 12)
            let scene = L10n.text(scenes[practice.row].titleKey)
            let referenceLabel = L10n.text("tutorial.referenceTray", openTrayLabel)
            ZStack(alignment: .topLeading) {
                if referenceTray {
                    Text(referenceLabel).font(.caption).foregroundStyle(.secondary).offset(x: 4, y: 9)
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(L10n.text("tutorial.currentScene", scene, String(practice.row + 1)))
                            .font(.system(size: 15, weight: .medium))
                        Text(L10n.text("tutorial.trayNotNeeded"))
                            .font(.callout).foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.leading, size.width * scale + 24).padding(.top, 22)
                } else if !practice.trayOpen {
                    Button { practice.perform(.openTray, keyboard: false) } label: {
                        Label(L10n.text("tutorial.previewTray"), systemImage: "play.fill")
                    }
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                // Keep one tray alive so changing lessons animates its size and position.
                trayRows
                    .padding(8).frame(width: size.width, height: size.height)
                    .background(Color(nsColor: panel.surface).opacity(referenceTray ? 0.88 : 1), in: shape)
                    .shadow(color: .black.opacity(referenceTray ? 0.04 : 0.14), radius: 6, y: 3)
                    .overlay(shape.stroke(referenceTray ? Color.secondary.opacity(0.4) : .primary.opacity(0.1),
                                          style: StrokeStyle(dash: referenceTray ? [5, 4] : [])))
                    .scaleEffect(scale)
                    .position(x: referenceTray ? size.width * scale / 2 : geometry.size.width - size.width / 2,
                              y: referenceTray ? geometry.size.height - size.height * scale / 2 - 4 : size.height / 2)
                    .opacity(visible ? 1 : 0)
                    .allowsHitTesting(practice.trayOpen)
                    .accessibilityElement(children: referenceTray ? .ignore : .contain)
                    .accessibilityLabel(referenceTray ? referenceLabel : L10n.text("tutorial.openTitle"))
                    .accessibilityValue(referenceTray ? scene : "")
                    .accessibilityHidden(!visible)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: practice.step)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: practice.trayOpen)
    }

    private var trayRows: some View {
        VStack(spacing: 4) {
            ForEach(scenes.indices, id: \.self) { index in
                let title = L10n.text(scenes[index].titleKey)
                Button { practice.select(index) } label: {
                    HStack(spacing: 12) {
                        Text(String(index + 1)).monospacedDigit().foregroundStyle(.secondary)
                        Text(title).frame(width: 65, alignment: .leading)
                        Spacer(minLength: 0)
                        ForEach(scenes[index].icons, id: \.self) { icon in
                            Image(systemName: icon).frame(width: 18)
                        }
                        if shortcuts.rows.ids.indices.contains(index),
                           let binding = shortcuts.shortcut(for: .row(shortcuts.rows.ids[index])) {
                            Text(binding.label).font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 12)).padding(.horizontal, 12).frame(height: 29)
                    .background {
                        if practice.row == index {
                            RoundedRectangle(cornerRadius: 7).fill(panel.navigationSelection)
                                .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                        }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(title)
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
