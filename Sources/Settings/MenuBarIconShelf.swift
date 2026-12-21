import SwiftUI

struct MenuBarIconShelf: View {
    @Bindable var model: NativeMenuBarRowsSettingsModel
    @Binding var state: MenuBarInventoryState
    let itemDrag: MenuBarItemDragSession
    let isActive: Bool
    let compact: Bool
    @ViewState private var hovered: MenuBarItem?
    @FocusState private var focusedKey: String?

    private var query: String { state.receiving ? "" : model.search.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let groups = model.iconInventory(matching: query)
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                if state.isOpen {
                    expandedShelf(groups).transition(.opacity)
                }
            }
            .frame(height: state.isOpen ? expandedHeight : 0, alignment: .bottom)
            .clipped()
            if query.isEmpty {
                Divider().opacity(state.isOpen ? 1 : 0)
                permanentStrip(groups)
                    .frame(height: state.isOpen ? 54 : 66)
            }
            Divider()
        }
        .padding(.horizontal, 24)
        .contentShape(Rectangle())
        .overlay {
            if state.receiving {
                RoundedRectangle(cornerRadius: 11)
                    .fill(Color.accentColor.opacity(0.05))
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
                    .padding(6).allowsHitTesting(false)
            }
        }
        .modifier(MenuBarShortcutDrop(model: model, state: $state, itemDrag: itemDrag,
                                      isActive: isActive, area: .inventory))
        .onChange(of: state.visibleSource) { hovered = nil }
        .onChange(of: state.isOpen) { hovered = nil }
        .onChange(of: isActive) { hovered = nil }
    }

    private var expandedHeight: CGFloat { (compact ? 151 : 165) + (query.isEmpty ? 0 : 55) }

    private func expandedShelf(_ groups: MenuBarIconInventory) -> some View {
        VStack(spacing: compact ? 4 : 8) {
            MenuBarIconToolbar(model: model, state: $state, isActive: isActive,
                               isFiltering: !query.isEmpty, detail: detail)
            ScrollView {
                sections(groups)
            }
            .frame(height: query.isEmpty ? 108 : 163)
        }
        .padding(.top, compact ? 6 : 12).padding(.bottom, compact ? 4 : 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var detail: String {
        if state.receiving { return L10n.text("rows.settings.customRelease") }
        guard let hovered = hovered ?? focusedKey.flatMap({ model.liveItems(for: $0).first }) else { return "" }
        let rows = model.draft.rows.indices.filter { model.draft.contains(hovered.selectionKey, in: $0) }
        let place = rows.isEmpty
            ? L10n.text(hovered.canMove ? "rows.settings.permanent" : "rows.settings.readOnly")
            : rows.map { model.draft.title(for: $0) }.joined(separator: ", ")
        var parts = [model.shortName(for: hovered)]
        let assigned = model.baseline.selectedKeys.contains(hovered.selectionKey)
        if !assigned && hovered.canMove {
            parts.append(L10n.text(hovered.isCustom ? "rows.settings.customInventory" : "rows.settings.inventory"))
        }
        parts.append(place)
        if assigned != !rows.isEmpty { parts.append(L10n.text("rows.settings.pendingMembership")) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func sections(_ groups: MenuBarIconInventory) -> some View {
        let native = state.visibleSource == .discovered || !query.isEmpty
        let custom = state.visibleSource == .custom || !query.isEmpty
        let fixed = native && !groups.readOnly.isEmpty
        let assigned = native && !groups.assigned.isEmpty
        let shortcuts = custom && !groups.shortcuts.isEmpty
        VStack(alignment: .leading, spacing: 3) {
            if fixed { group("rows.settings.readOnly", groups.readOnly) }
            if fixed && assigned { Divider() }
            if assigned { group("rows.settings.inRows", groups.assigned) }
            if (fixed || assigned) && shortcuts { Divider() }
            if shortcuts {
                group(query.isEmpty ? "rows.settings.inRows" : "rows.settings.customInventory", groups.shortcuts)
            }
            let hasGroups = fixed || assigned || shortcuts
            if !query.isEmpty && (!groups.permanent.isEmpty || !groups.permanentShortcuts.isEmpty) {
                if hasGroups { Divider() }
                permanentStrip(groups)
            } else if !hasGroups {
                Text(emptyMessage).font(SettingsTypography.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 96)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyMessage: String {
        if !query.isEmpty { return L10n.text("rows.settings.noItems") }
        if state.visibleSource == .custom { return L10n.text("rows.settings.customDrop") }
        if !model.available { return model.unavailableMessage }
        return L10n.text(model.loading ? "rows.settings.loading" : "rows.settings.noAssigned")
    }

    private func label(_ key: String) -> some View {
        Text(L10n.text(key)).font(SettingsTypography.caption).fontWeight(.medium)
            .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            .frame(width: 80, height: 32, alignment: .leading)
    }

    private func group(_ key: String, _ items: [MenuBarItem]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            label(key)
            MenuBarIconTrayLayout(spacing: 4) { inventoryItems(items, named: !query.isEmpty) }
        }
    }

    private func permanentStrip(_ groups: MenuBarIconInventory) -> some View {
        HStack(spacing: 0) {
            label("rows.settings.permanent")
            if groups.permanent.isEmpty && groups.permanentShortcuts.isEmpty {
                Text(L10n.text(query.isEmpty ? "rows.settings.noPermanent" : "rows.settings.noItems"))
                    .font(SettingsTypography.caption).foregroundStyle(.tertiary)
                    .padding(.leading, 6)
            } else {
                ViewThatFits(in: .horizontal) {
                    permanentIcons(groups).fixedSize()
                    MenuBarIconStrip { permanentIcons(groups) }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func permanentIcons(_ groups: MenuBarIconInventory) -> some View {
        HStack(spacing: 6) {
            inventoryItems(groups.permanent)
            if !groups.permanent.isEmpty && !groups.permanentShortcuts.isEmpty {
                Divider().frame(height: 18).padding(.horizontal, 4)
            }
            inventoryItems(groups.permanentShortcuts)
        }
    }

    private func inventoryItems(_ items: [MenuBarItem], named: Bool = false) -> some View {
        let assigned = model.draft.selectedKeys
        return ForEach(items) { item in
            Menu {
                actions(for: item)
            } label: {
                HStack(spacing: 0) {
                    MenuBarItemChip(model: model, item: item)
                    if named {
                        Text(model.shortName(for: item)).font(SettingsTypography.caption)
                            .lineLimit(1).frame(maxWidth: 106, alignment: .leading)
                    }
                }
            }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(width: named ? 142 : 38, height: 32, alignment: .leading)
                // AppKit needs a titled menu to announce an icon-only menu button.
                .accessibilityRepresentation {
                    Menu(model.shortName(for: item)) { actions(for: item) }
                        .menuStyle(.borderlessButton)
                }
                .modifier(MenuBarItemHints(
                    model: model, item: item, grouped: true, assigned: assigned.contains(item.selectionKey)
                ))
                .onDrag { itemDrag.begin(MenuBarItemDrag(key: item.selectionKey)) }
                .onDragSessionUpdated { if case .ended = $0.phase { itemDrag.cancel() } }
                .disabled(!item.canMove || model.applying)
                .focused($focusedKey, equals: item.selectionKey)
                .onHover { inside in
                    if inside {
                        hovered = item
                    } else if hovered?.id == item.id {
                        hovered = nil
                    }
                }
        }
    }

    @ViewBuilder private func actions(for item: MenuBarItem) -> some View {
        ForEach(model.draft.rows.indices, id: \.self) { row in
            Button(model.draft.title(for: row)) { model.insert(item.selectionKey, in: row) }
                .disabled(model.draft.contains(item.selectionKey, in: row))
        }
        if item.isCustom {
            Divider()
            Button(L10n.text("rows.settings.customEdit")) { model.editCustom(item.selectionKey) }
            Button(L10n.text("rows.settings.customDelete"), role: .destructive) { confirmDeleteCustom(item) }
                .disabled(model.hasChanges || model.applying)
            if model.hasChanges {
                Text(L10n.text("rows.settings.customDeletePending"))
            }
        }
    }

    private func confirmDeleteCustom(_ item: MenuBarItem) {
        guard item.isCustom, !model.hasChanges, !model.applying else { return }
        let alert = NSAlert()
        alert.icon = AppIdentity.appIcon
        alert.messageText = L10n.text("rows.settings.customDeleteConfirm", model.shortName(for: item))
        alert.informativeText = L10n.text("rows.settings.customDeleteDetail")
        alert.addButton(withTitle: L10n.text("rows.settings.customDelete")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.text("workspaces.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn, !model.hasChanges, !model.applying else { return }
        model.deleteCustom(item.selectionKey)
    }
}
