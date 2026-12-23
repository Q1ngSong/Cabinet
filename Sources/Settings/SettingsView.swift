import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: CabinetModel
    @ViewState private var helpTab: HelpTab?
    @ViewState private var tutorialAfterHelp = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var hoveredPage: CabinetPage?
    @AppStorage("helpViewedVersion") private var viewedVersion = ""

    private var panel: PanelAppearance { PanelAppearance(material: model.panelMaterial, dark: scheme == .dark) }

    var body: some View {
        let accent = Color(nsColor: panel.accent)
        let switchTint = panel.material == .titanium ? panel.swatch(0x326fbd, 0x3585da) : accent
        GeometryReader { room in
            let width = SettingsPageLayout.navigationWidth(available: room.size.width)
            let compact = width == SettingsPageLayout.collapsedNavigationWidth
            HStack(spacing: 0) {
                sidebar(compact: compact)
                    .frame(width: width - 7)
                    .clipped()
                    .modifier(SidebarSurface(tuning: model.panelTuning))
                    .padding(.top, SettingsPageLayout.headerHeight)
                    .padding([.leading, .bottom], 7)
                SettingsPages(model: model, showGuide: { helpTab = .guide })
                    .environment(\.settingsCompactLayout, room.size.width - width < 600)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: compact)
            .environment(\.panelMaterial, model.panelMaterial)
            .tint(accent)
            .toggleStyle(SwitchToggleStyle(tint: switchTint))
            .disabled(model.editor.shortcutEditor != nil)
            .accessibilityHidden(model.editor.shortcutEditor != nil)
            .blur(radius: model.editor.shortcutEditor == nil ? 0 : 3)
            .overlay {
                if let draft = model.editor.shortcutEditor {
                    ZStack {
                        Color.black.opacity(0.36).contentShape(Rectangle())
                        CustomItemEditor(draft: draft, embedded: true)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.1)) }
                            .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .sheet(item: $helpTab, onDismiss: {
                if tutorialAfterHelp { tutorialAfterHelp = false; model.showTutorial() }
            }) { tab in
                HelpSheet(initialTab: tab, availableSize: room.size,
                          appearance: model.nativeAppearance, startTutorial: {
                              tutorialAfterHelp = true; helpTab = nil
                          })
            }
        }
        .environment(\.locale, Locale(identifier: model.language))
        .padding(SettingsPageLayout.windowOuterInset)
        .background(panel.shell)
    }

    private var sidebarLabelTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        let fade = AnyTransition.offset(x: -6).combined(with: .opacity)
        return .asymmetric(insertion: fade.animation(.easeIn(duration: 0.12).delay(0.12)),
                           removal: fade.animation(.easeOut(duration: 0.09)))
    }

    private func sidebar(compact: Bool) -> some View {
        VStack(spacing: 22) {
            Button {
                let initial: HelpTab = viewedVersion == CabinetApp.version ? .thanks : .changelog
                viewedVersion = CabinetApp.version
                helpTab = initial
            } label: {
                HStack(spacing: 8) {
                    Image(nsImage: AppIdentity.brandImage).resizable().interpolation(.high)
                        .frame(width: 36, height: 36)
                        .overlay(alignment: .topTrailing) {
                            if compact { unreadBadge.offset(x: 4) }
                        }
                    if !compact {
                        Text(AppIdentity.brandName).font(SettingsTypography.brand).lineLimit(1).minimumScaleFactor(0.78)
                            .transition(sidebarLabelTransition)
                        unreadBadge
                    }
                }
                .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
                .padding(.horizontal, compact ? 0 : 4).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(L10n.text("help.title")).padding(.top, 17)
            VStack(spacing: 4) {
                ForEach([CabinetPage.menuBar, .shortcuts, .settings], id: \.self) { page in
                    navigationButton(page, compact: compact)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                navigationButton(.beta, compact: compact)
                navigationButton(.diagnostics, compact: compact)
            }.padding(.bottom, 12)
        }
        .padding(.horizontal, compact ? 0 : 11)
    }

    @ViewBuilder private var unreadBadge: some View {
        if viewedVersion != CabinetApp.version {
            Image(systemName: "bubble.left.fill").font(.system(size: 9)).foregroundStyle(.secondary)
        }
    }

    private func navigationButton(_ page: CabinetPage, compact: Bool) -> some View {
        let active = page == model.page
        let radius: CGFloat = compact ? 10 : 11
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let height: CGFloat = 38
        return Button { model.page = page } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol).font(.system(size: 16, weight: .medium)).frame(width: 18)
                    .foregroundStyle(Color(nsColor: active ? panel.accent : panel.secondary))
                    .overlay(alignment: .topTrailing) {
                        if compact { updateBadge(for: page).offset(x: 7, y: -5) }
                    }
                if !compact {
                    Text(page.title).font(SettingsTypography.sidebarItem).fontWeight(active ? .semibold : .regular)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .transition(sidebarLabelTransition)
                    updateBadge(for: page)
                }
            }
            .frame(width: compact ? height : nil)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: height, alignment: compact ? .center : .leading)
            .padding(.horizontal, compact ? 0 : 12)
            .background {
                if active {
                    SettingsCard(selected: true, radius: radius)
                } else if hoveredPage == page {
                    shape.fill(.primary.opacity(0.055))
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(shape)
        }.buttonStyle(.plain).help(page.title)
            .onHover { hoveredPage = $0 ? page : nil }
            .accessibilityLabel(page.title)
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private func updateBadge(for page: CabinetPage) -> some View {
        if page == .diagnostics, let version = model.updates.availableVersion {
            Circle().fill(.tint).frame(width: 6, height: 6)
                .accessibilityLabel(L10n.text("updates.available", version))
        }
    }
}

/// Keep visited editors mounted so navigation preserves layout, scrolling and local state.
private struct SettingsPages: View {
    @Bindable var model: CabinetModel
    let showGuide: () -> Void
    @ViewState private var visited = Set<CabinetPage>()
    var body: some View {
        ZStack {
            ForEach(CabinetPage.allCases.filter { visited.contains($0) || $0 == model.page }, id: \.self) { page in
                Group {
                    switch page {
                    case .menuBar:
                        NativeMenuBarRowsSettingsPage(model: model.editor, showMenuBarIcon: model.showMenuBarIcon,
                                                     isActive: model.page == .menuBar,
                                                     showShortcuts: { model.page = .shortcuts }, showGuide: showGuide)
                    case .shortcuts: ShortcutsPage(shortcuts: model.shortcuts, isActive: model.page == .shortcuts)
                    case .settings: GeneralPage(model: model)
                    case .beta: BetaPage(model: model)
                    case .diagnostics: DiagnosticsPage(model: model)
                    }
                }
                .settingsPageTitle(page.title)
                .opacity(page == model.page ? 1 : 0)
                .allowsHitTesting(page == model.page)
                .disabled(page != model.page)
                .accessibilityHidden(page != model.page)
                .zIndex(page == model.page ? 1 : 0)
            }
        }
        .onChange(of: model.page, initial: true) { _, page in visited.insert(page) }
    }

}

private struct GeneralPage: View {
    @Bindable var model: CabinetModel
    var body: some View {
        Form {
            Section(L10n.text("settings.interface")) {
                AppearancePicker(selection: $model.appearance, material: $model.panelMaterial,
                                 tuning: $model.panelTuning)
                    .id(model.windowVisible)
                Picker(L10n.text("settings.language"), selection: $model.language) {
                    ForEach(L10n.languages) { language in
                        Text(language.name).tag(language.id)
                    }
                }
            }
            Section(L10n.text("settings.preferences")) {
                Toggle(L10n.text("settings.launchAtLogin"),
                       isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                Toggle(L10n.text("settings.showMenuBarIcon"), isOn: $model.showMenuBarIcon)
                if !model.showMenuBarIcon {
                    Text(L10n.text("settings.hiddenIconHint",
                                  (model.shortcuts.values[.openTray] ?? CabinetCommand.openTray.defaultShortcut).label))
                        .font(.caption).foregroundStyle(.secondary)
                    if let error = model.shortcuts.error(for: .command(.openTray)) {
                        Button(L10n.text("settings.fixTrayShortcut", error)) { model.page = .shortcuts }
                    }
                }
                if let error = model.settingsError { Text(error).foregroundStyle(.secondary) }
                // The frost slider is hidden for now; the tray is always opaque (owner, 2026-12-19).
                // Bring it back together with `MenuBarTrayStyle.offersFrost`.
                // TrayAppearanceRows()
                Picker(L10n.text("settings.trayAnimation"), selection: $model.trayAnimationEffect) {
                    ForEach(MenuBarTrayAnimation.Effect.allCases, id: \.self) { effect in
                        Text(L10n.text("settings.trayAnimation." + effect.rawValue)).tag(effect)
                    }
                }
                HStack {
                    Text(L10n.text("settings.trayAnimation.duration"))
                    Spacer(minLength: 12)
                    Slider(value: $model.trayAnimationDuration, in: MenuBarTrayAnimation.durationRange, step: 0.05)
                        .frame(width: 180)
                        .accessibilityLabel(L10n.text("settings.trayAnimation.duration"))
                    Text(String(format: "%.2f s", model.trayAnimationDuration))
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                }.disabled(model.trayAnimationEffect == .none)
                HStack(alignment: .top) {
                    Text(L10n.text("settings.trayAnimation.hint")).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Button(L10n.text("settings.trayAnimation.preview")) { model.previewTrayAnimation() }
                }
            }
            Section(L10n.text("tutorial.gettingStarted")) {
                HStack(spacing: 14) {
                    Image(nsImage: AppIdentity.appIcon).resizable().interpolation(.high)
                        .frame(width: 44, height: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("tutorial.settingsTitle")).fontWeight(.medium)
                        Text(L10n.text("tutorial.settingsHint")).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.text("tutorial.start"), action: model.showTutorial)
                        .fixedSize()
                }.padding(.vertical, 5)
            }
        }.settingsFormStyle()
    }
}

private struct BetaPage: View {
    @Bindable var model: CabinetModel
    var body: some View {
        Form {
            Section {
                Toggle(L10n.text("settings.notificationCenterLinkBeta"), isOn: $model.notificationCenterLinkEnabled)
                Text(L10n.text("settings.notificationCenterLinkBetaHint"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            BadgeRevealSection(model: model)
        }.settingsFormStyle()
    }
}

private struct ShortcutsPage: View {
    @Bindable var shortcuts: CabinetShortcuts
    var isActive: Bool
    @ViewState private var recording: CabinetShortcutAction?
    @ViewState private var matchMode: ShortcutMatchMode = .functional
    @ViewState private var monitor: Any?
    @ViewState private var rowsExpanded = false

    var body: some View {
        SettingsPageTemplate {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    shortcutRows(CabinetCommand.allCases.map(CabinetShortcutAction.command))
                    Divider().padding(.horizontal, 14)
                    DisclosureGroup(isExpanded: $rowsExpanded) {
                        VStack(alignment: .leading, spacing: 8) {
                            shortcutRows(shortcuts.rows.ids.map(CabinetShortcutAction.row))
                            Text(L10n.text("shortcuts.rowHint"))
                                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 14)
                        }.padding(.top, 8)
                    } label: {
                        HStack {
                            Text(L10n.text("shortcuts.directRows"))
                            Spacer()
                            Text(L10n.text("shortcuts.rowPattern")).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 14)
                    Text(L10n.text("shortcuts.hint"))
                        .font(.caption).foregroundStyle(.secondary).padding(14)
                }.padding(20)
            }
        }.onDisappear(perform: stopRecording)
            .onChange(of: isActive) { _, active in if !active { stopRecording() } }
            .onChange(of: rowsExpanded) { _, expanded in if !expanded { stopRecording() } }
            // Presenting a sheet keeps this page mounted, but ends its recording session.
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stopRecording() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in stopRecording() }
    }

    private func shortcutRows(_ actions: [CabinetShortcutAction]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(actions, id: \.self) { action in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(shortcuts.title(for: action)); Spacer()
                        Button(recording == action ? L10n.text("shortcuts.record") : shortcuts.shortcut(for: action)?.label ?? "—") {
                            record(action)
                        }.frame(width: 150)
                        Button { stopRecording(); _ = shortcuts.reset(action) } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }.help(L10n.text("shortcuts.reset"))
                    }
                    if recording == action {
                        Picker(L10n.text("shortcuts.matchMode"), selection: $matchMode) {
                            Text(L10n.text("shortcuts.functional")).tag(ShortcutMatchMode.functional)
                            Text(L10n.text("shortcuts.physical")).tag(ShortcutMatchMode.physical)
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                        Text(L10n.text(matchMode == .physical ? "shortcuts.physicalHint" : "shortcuts.functionalHint"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let error = shortcuts.error(for: action) { Text(error).font(.caption).foregroundStyle(.secondary) }
                }.padding(14)
                if action != actions.last { Divider().padding(.horizontal, 14) }
            }
        }
    }

    private func record(_ action: CabinetShortcutAction) {
        stopRecording()
        guard let window = NSApp.keyWindow else { return }
        matchMode = shortcuts.shortcut(for: action)?.mode ?? .functional
        shortcuts.suspendRecordingHotkeys(); recording = action
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard let window, window.isKeyWindow, event.window === window else {
                stopRecording()
                return event
            }
            if event.keyCode != 53 {
                let shortcut = CabinetShortcut(event: event, mode: matchMode)
                if !shortcuts.set(shortcut, for: action) { return nil }
            }
            stopRecording()
            return nil
        }
    }
    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if recording != nil { shortcuts.resumeRecordingHotkeys() }
        monitor = nil; recording = nil
    }
}
