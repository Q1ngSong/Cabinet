import SwiftUI

/// macOS 27 groups apps and supported system controls without moving their original icons.
struct NativeMenuBarRowsSettingsPage: View {
    @Bindable var model: NativeMenuBarRowsSettingsModel
    var isActive = true
    var showShortcuts: () -> Void = {}
    @AppStorage("menuBarUsageHintsExpanded") private var hintsExpanded = true
    @ViewState private var hoveredMembership: String?
    @ViewState private var rowViewport: CGRect = .zero
    @ViewState private var itemDrag = MenuBarItemDragSession()
    @FocusState private var focusedMembership: String?
    @FocusState private var focusedRemove: String?

    var body: some View {
        SettingsPageTemplate {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    MenuBarIconPicker()
                    Text(L10n.text("rows.settings.clickHint"))
                        .font(SettingsTypography.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.text("rows.settings.shortcuts"), action: showShortcuts)
                }.controlSize(.small).padding(.horizontal, 24).padding(.vertical, 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if model.visibilityIsSuspended {
                            Text(L10n.text("rows.settings.nativeResetDone"))
                                .font(SettingsTypography.caption).foregroundStyle(.secondary)
                        }
                        inventory
                        Divider()
                        MenuBarReorderableRows(rows: model.draft.rows, rowIDs: model.rowIDs, spacing: 20,
                            enabled: isActive && !model.applying, viewport: rowViewport, move: model.moveRow) { row, handle in
                            rowEditor(row, handle: handle)
                        }
                        Button(L10n.text("rows.settings.addRow")) { model.resize(to: model.draft.rows.count + 1) }
                            .disabled(model.applying)
                        DisclosureGroup(L10n.text("rows.settings.usageNotes"), isExpanded: $hintsExpanded) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.text("rows.settings.nativeDescription"))
                                Text(L10n.text("rows.settings.nativeUnassignedHint"))
                            }.padding(.top, 8)
                        }.font(SettingsTypography.caption).foregroundStyle(.secondary)
                    }.padding(24)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rowViewport = $0 }
                Divider()
                HStack(spacing: 12) {
                    let status = model.statusMessage ?? (model.hasChanges ? L10n.text("rows.settings.pending") : "")
                    Text(status).font(SettingsTypography.caption).foregroundStyle(.secondary)
                        .lineLimit(2).help(status).frame(maxWidth: .infinity, alignment: .leading)
                    if model.applying || model.loading { ProgressView().controlSize(.small) }
                    Button(L10n.text("rows.settings.nativeReset")) { Task { await model.resetLayout() } }
                        .help(L10n.text("rows.settings.nativeResetHelp")).disabled(model.applying)
                    Button(L10n.text("rows.settings.revert")) { model.revert() }
                        .disabled(!model.hasChanges || model.applying)
                    Button(L10n.text(model.applying ? "rows.settings.applying" : "rows.settings.apply")) {
                        Task { await model.apply() }
                    }.buttonStyle(.borderedProminent)
                        .disabled((!model.hasChanges && !model.visibilityIsSuspended) || model.applying || model.loading || !model.available)
                }.controlSize(.small).padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
        .onChange(of: isActive) { _, active in if !active { itemDrag.cancel() } }
        .onDisappear { itemDrag.cancel() }
    }

    private var inventory: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("rows.settings.inventory")).font(SettingsTypography.sectionTitle)
                Text("\(model.discoveredItemCount)").font(SettingsTypography.caption).foregroundStyle(.secondary)
                Spacer()
            }
            TextField(L10n.text("rows.settings.search"), text: $model.search).textFieldStyle(.roundedBorder)
            if model.filteredItems.isEmpty {
                Text(!model.available ? model.unavailableMessage : L10n.text(model.loading ? "rows.settings.loading" : "rows.settings.noItems"))
                    .font(SettingsTypography.caption).foregroundStyle(.secondary)
            } else {
                MenuBarIconTrayLayout(spacing: 8) {
                    let assigned = model.draft.selectedKeys
                    ForEach(model.filteredItems) { item in
                        Menu {
                            ForEach(model.draft.rows.indices, id: \.self) { row in
                                Button(model.draft.title(for: row)) { model.insert(item.selectionKey, in: row) }
                                    .disabled(model.draft.contains(item.selectionKey, in: row))
                            }
                        } label: { itemChip(item, showsName: true) }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden)
                            .frame(height: 32)
                            .environment(\.colorScheme, .dark)
                            .overlay(alignment: .topLeading) {
                                if assigned.contains(item.selectionKey) {
                                    Circle().fill(Color.green).frame(width: 6, height: 6)
                                        .overlay { Circle().strokeBorder(.black.opacity(0.25), lineWidth: 0.5) }
                                        .padding(.leading, 22).padding(.top, 2)
                                        .allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                            .accessibilityValue([model.itemStatus(item), assigned.contains(item.selectionKey)
                                ? L10n.text("rows.settings.assigned") : ""].filter { !$0.isEmpty }.joined(separator: ". "))
                            .onDrag { itemDrag.begin(MenuBarItemDrag(key: item.selectionKey)) }
                            .onDragSessionUpdated { if case .ended = $0.phase { itemDrag.cancel() } }
                            .disabled(!item.canMove || model.applying)
                    }
                }.padding(12).background { menuBarBackground }
            }
            Text(L10n.text("rows.settings.nativeUnassignedCount", String(model.unassignedCount)))
                .font(SettingsTypography.caption).foregroundStyle(.secondary)
        }
    }

    private func rowEditor(_ row: Int, handle: MenuBarRowDragHandle) -> some View {
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                handle
                MenuBarRowTitle(title: model.draft.title(for: row), enabled: isActive && !model.applying) {
                    model.renameRow(row, to: $0)
                }
                if row == model.currentRow && !model.visibilityIsSuspended {
                    Text(L10n.text("rows.settings.current")).font(SettingsTypography.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(L10n.text("rows.settings.nativeItems", String(model.draft.rows[row].count)))
                    .font(SettingsTypography.caption).foregroundStyle(.secondary)
                Button(L10n.text("rows.settings.showRow")) { Task { await model.selectRow(row) } }
                    .disabled(model.hasChanges || model.applying || model.loading || !model.available)
                Button { confirmRemoveRow(row) } label: { Image(systemName: "trash") }
                    .disabled(model.draft.rows.count == 1 || model.applying)
                    .help(L10n.text("rows.settings.removeRow", model.draft.title(for: row)))
            }.controlSize(.small)
            MenuBarIconStrip {
                HStack(spacing: 8) {
                    ForEach(model.draft.rows[row], id: \.self) { key in
                        let membership = "\(row):\(key)"
                        let showsRemove = hoveredMembership == membership || focusedMembership == membership || focusedRemove == membership
                        HStack(spacing: 4) {
                            ForEach(model.rowItems(for: key)) { item in itemChip(item) }
                        }
                        .padding(4).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(alignment: .bottomTrailing) {
                            Button { model.remove(key, from: row) } label: {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color(white: 0.3)).font(.system(size: 10))
                                    .frame(width: 14, height: 14)
                            }
                            .buttonStyle(.plain).help(L10n.text("rows.settings.removeItem"))
                            .accessibilityLabel(L10n.text("rows.settings.removeItem"))
                            .opacity(showsRemove ? 1 : 0).allowsHitTesting(showsRemove)
                            .focused($focusedRemove, equals: membership)
                        }
                        .contentShape(Rectangle())
                        .onHover { hoveredMembership = $0 ? membership : nil }
                        .focusable().focused($focusedMembership, equals: membership)
                        .onDeleteCommand { model.remove(key, from: row) }
                        .accessibilityAction(named: L10n.text("rows.settings.removeItem")) { model.remove(key, from: row) }
                        .onDrag { itemDrag.begin(MenuBarItemDrag(key: key, sourceRow: model.rowIDs[row])) }
                        .onDragSessionUpdated { if case .ended = $0.phase { itemDrag.cancel() } }
                        .dragConfiguration(.init(operationsWithinApp: .init(allowCopy: false, allowMove: true),
                                                 operationsOutsideApp: .init(allowCopy: false)))
                        .overlay { dropTarget(in: row, before: key) }
                    }
                    if model.draft.rows[row].isEmpty {
                        Text(L10n.text("rows.settings.drop")).font(SettingsTypography.caption).foregroundStyle(.white.opacity(0.55))
                    }
                }.padding(.horizontal, 12).frame(minHeight: 48, alignment: .leading)
            }.background { menuBarBackground }
                .background { dropTarget(in: row) }
                .disabled(model.applying)
        }
    }

    private func itemChip(_ item: MenuBarItem, showsName: Bool = false) -> some View {
        let iconSize: CGFloat = showsName || !MenuBarSystemIcons.isSystemItem(item) ? 24 : 18
        return HStack(spacing: 6) {
            Group {
                if let image = model.images[item.id] {
                    Image(decorative: image, scale: 2).resizable().scaledToFit().frame(width: iconSize, height: iconSize)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "app").font(.system(size: iconSize)).frame(width: 24, height: 24)
                }
            }
            if showsName {
                Text(model.shortName(for: item)).font(SettingsTypography.caption).lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading).fixedSize(horizontal: true, vertical: false)
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 4)
        .help(model.help(for: item))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MenuBarItemName.isLiveActivity(item) ? model.shortName(for: item) : item.title)
        .accessibilityValue(model.itemStatus(item))
    }

    private var menuBarBackground: some View {
        Color(red: 0.16, green: 0.18, blue: 0.20).clipShape(RoundedRectangle(cornerRadius: 10))
    }
    private func dropTarget(in row: Int, before key: String? = nil) -> MenuBarItemDropTarget {
        MenuBarItemDropTarget(session: itemDrag, enabled: isActive && !model.applying) {
            model.drop($0, in: row, before: key)
        }
    }
    private func confirmRemoveRow(_ row: Int) {
        guard !model.applying, model.draft.rows.indices.contains(row), model.draft.rows.count > 1 else { return }
        let draft = model.draft
        if !draft.rows[row].isEmpty {
            let alert = NSAlert()
            alert.icon = AppIdentity.appIcon
            let title = draft.title(for: row)
            alert.messageText = L10n.text("rows.settings.removeRowConfirm", title)
            alert.informativeText = L10n.text("rows.settings.removeRowDetail")
            alert.addButton(withTitle: L10n.text("rows.settings.removeRow", title)).hasDestructiveAction = true
            alert.addButton(withTitle: L10n.text("workspaces.cancel"))
            guard alert.runModal() == .alertFirstButtonReturn, draft == model.draft else { return }
        }
        model.removeRow(at: row)
    }
}
