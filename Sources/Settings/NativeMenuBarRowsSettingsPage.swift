import SwiftUI

/// macOS 27 groups apps and supported system controls without moving their original icons.
struct NativeMenuBarRowsSettingsPage: View {
    @Bindable var model: NativeMenuBarRowsSettingsModel
    var showMenuBarIcon = true
    var isActive = true
    var showShortcuts: () -> Void = {}
    var showGuide: () -> Void = {}
    @ViewState private var addRowHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var hoveredMembership: String?
    @ViewState private var selectedMembership: String?
    @ViewState private var hoveredRowActions: UUID?
    @ViewState private var rowActionFrames: [UUID: CGRect] = [:]
    @ViewState private var rowViewport: CGRect = .zero
    @ViewState private var inventory = MenuBarInventoryState()
    @ViewState private var rowHover = MenuBarRowHover()
    @ViewState private var itemDrag = MenuBarItemDragSession()
    @FocusState private var focusedMembership: String?
    @FocusState private var focusedRemove: String?
    @FocusState private var focusedRowVisibility: UUID?
    @FocusState private var focusedRowRemove: UUID?

    var body: some View {
        SettingsPageTemplate {
            GeometryReader { room in
                VStack(spacing: 0) {
                    MenuBarIconShelf(model: model, state: $inventory, itemDrag: itemDrag,
                                     isActive: isActive, availableHeight: room.size.height)
                        .padding(.horizontal, 24)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            MenuBarReorderableRows(rows: model.draft.rows, rowIDs: model.rowIDs, spacing: 20,
                                enabled: canEditRows, viewport: rowViewport, move: model.moveRow, content: rowEditor)
                            addRowCard
                        }.padding(24)
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rowViewport = $0 }
                    Divider()
                    footer
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.36), value: inventory.isOpen)
            }
        } headerActions: {
            HStack {
                MenuBarIconPicker()
                    .buttonStyle(.plain)
                    .disabled(!showMenuBarIcon)
                    .opacity(showMenuBarIcon ? 1 : 0.4)
                    .contextMenu { Button(L10n.text("rows.settings.shortcuts"), action: showShortcuts) }
                Spacer()
            }
        }
        .onChange(of: model.draft.rows) { rowHover.clear(); hoveredMembership = nil }
        .onChange(of: focusedRemove ?? focusedMembership) { _, focus in
            // A click also sets focus. Keep the hovered sibling and its delayed return to the count.
            let overIcon = focus == hoveredMembership && rowHover.displayed != nil
            rowHover.focus(overIcon ? nil : focus)
        }
        .onChange(of: isActive) { _, active in if !active { endInteractions() } }
        .onDisappear(perform: endInteractions)
    }

    private func endInteractions() {
        itemDrag.cancel()
        inventory.finishDrop(accepted: false)
        hoveredRowActions = nil
        hoveredMembership = nil
        rowHover.clear()
    }

    private var footer: some View {
        HStack(spacing: 12) {
            usageHintsButton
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
                .disabled((!model.hasChanges && !model.visibilityIsSuspended)
                          || model.applying || model.loading || !model.available)
        }.controlSize(.small).padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var dashedPlus: some View {
        Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary).frame(width: 22, height: 22)
            .background {
                Circle().strokeBorder(Color.secondary.opacity(0.7),
                    style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 3]))
            }
    }

    private var addRowCard: some View {
        let title = model.draft.title(for: model.draft.rows.count)
        return Button { model.resize(to: model.draft.rows.count + 1) } label: {
            ZStack {
                Text(title).font(SettingsTypography.sectionTitle).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                dashedPlus
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .padding(12)
            .background(Color.accentColor.opacity(addRowHovered ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(addRowHovered ? Color.accentColor : Color.secondary.opacity(0.35),
                                  style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).disabled(model.applying)
            .accessibilityLabel(L10n.text("rows.settings.addRow")).accessibilityValue(title)
            .help(L10n.text("rows.settings.addRow"))
            .onHover { addRowHovered = $0 }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: addRowHovered)
    }

    private var usageHintsButton: some View {
        Button(action: showGuide) {
            Label(L10n.text("rows.settings.usageNotes"), systemImage: "info.circle")
        }
    }

    private var canEditRows: Bool { isActive && !model.applying && model.shortcutEditor == nil }

    private func rowDetail(_ row: Int, groups: [(key: String, items: [MenuBarItem])]) -> String {
        if let icon = rowHover.displayed {
            if icon.row == model.rowIDs[row] { return icon.name }
        } else if let focus = rowHover.keyboardFocus,
                  let item = groups.first(where: { "\(row):\($0.key)" == focus })?.items.first {
            return model.shortName(for: item)
        }
        let count = groups.reduce(0) { $0 + $1.items.count }
        return L10n.text("rows.settings.nativeItems", String(count))
    }

    private func rowEditor(_ row: Int, handle: MenuBarRowDragHandle) -> some View {
        let id = model.rowIDs[row]
        let groups = model.draft.rows[row].map { (key: $0, items: model.rowItems(for: $0)) }
        let visible = model.draft.isVisible(row)
        let current = row == model.highlightedRow
        let actionsExpanded = hoveredRowActions == id || focusedRowVisibility == id || focusedRowRemove == id
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                handle
                MenuBarRowTitle(title: model.draft.title(for: row), enabled: canEditRows) {
                    model.renameRow(row, to: $0)
                }
                .opacity(visible ? 1 : 0.55)
                .accessibilityValue(visible ? "" : L10n.text("rows.settings.hidden"))
                Spacer()
                Text(rowDetail(row, groups: groups)).lineLimit(1).truncationMode(.tail)
                    .font(SettingsTypography.caption).foregroundStyle(.secondary)
                rowActions(row)
            }.controlSize(.small)
                .frame(minHeight: 24)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: actionsExpanded)
                .coordinateSpace(name: id)
                .onContinuousHover { phase in
                    guard hoveredRowActions == id else { return }
                    if case .active(let point) = phase, rowActionFrames[id]?.contains(point) == true { return }
                    hoveredRowActions = nil; focusedRowVisibility = nil; focusedRowRemove = nil
                }
            MenuBarIconStrip {
                HStack(spacing: 8) {
                    ForEach(groups, id: \.key) { group in
                        let key = group.key
                        let membership = "\(row):\(key)"
                        let showsRemove = hoveredMembership == membership || focusedMembership == membership || focusedRemove == membership
                        let highlighted = focusedMembership == membership || focusedRemove == membership
                            || (selectedMembership == membership && focusedMembership == nil && focusedRemove == nil)
                        HStack(spacing: 4) {
                            ForEach(group.items) { item in
                                let icon = MenuBarRowHover.Icon(row: id, key: item.id, name: model.shortName(for: item))
                                MenuBarItemChip(model: model, item: item)
                                    .modifier(MenuBarItemHints(model: model, item: item))
                                    .onHover { inside in
                                        if inside { rowHover.enter(icon) } else { rowHover.leave(icon) }
                                    }
                            }
                        }
                        .padding(4).background(Color.primary.opacity(highlighted || showsRemove ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2)
                                .opacity(highlighted ? 1 : 0)
                                .allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            let selecting = selectedMembership != membership
                            selectedMembership = selecting ? membership : nil
                            focusedMembership = selecting ? membership : nil
                            if selecting { Task { await model.selectRow(row) } }
                        }
                        .accessibilityAddTraits(selectedMembership == membership ? .isSelected : [])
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
                        .onHover { inside in
                            if inside {
                                hoveredMembership = membership
                            } else if hoveredMembership == membership {
                                hoveredMembership = nil
                            }
                        }
                        // Only an explicit selection should capture editing keys or initial focus.
                        .focusable(interactions: selectedMembership == membership ? .edit : .activate)
                        .focused($focusedMembership, equals: membership).focusEffectDisabled()
                        .onDeleteCommand { model.remove(key, from: row) }
                        .accessibilityAction(named: L10n.text("rows.settings.showRow")) { Task { await model.selectRow(row) } }
                        .accessibilityAction(named: L10n.text("rows.settings.removeItem")) { model.remove(key, from: row) }
                        .onDrag {
                            rowHover.clear()
                            return itemDrag.begin(MenuBarItemDrag(key: key, sourceRow: id))
                        }
                        .onDragSessionUpdated { if case .ended = $0.phase { itemDrag.cancel() } }
                        .dragConfiguration(.init(operationsWithinApp: .init(allowCopy: false, allowMove: true),
                                                 operationsOutsideApp: .init(allowCopy: false)))
                        .overlay { dropTarget(in: row, before: key) }
                    }
                    if groups.isEmpty {
                        Text(L10n.text("rows.settings.drop")).font(SettingsTypography.caption).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 12).frame(minHeight: 48, alignment: .leading)
            }.background {
                SettingsCard(selected: current, radius: 12)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: current)
            }
                .background { dropTarget(in: row) }
                .disabled(model.applying)
        }
    }

    private func rowActions(_ row: Int) -> some View {
        let id = model.rowIDs[row]
        let visible = model.draft.isVisible(row)
        let lastVisible = visible && model.draft.visibleRows.count == 1
        let visibilityLabel = L10n.text(visible ? "rows.settings.hideRow" : "rows.settings.unhideRow", model.draft.title(for: row))
        let removeLabel = L10n.text("rows.settings.removeRow", model.draft.title(for: row))
        let expanded = hoveredRowActions == id || focusedRowVisibility == id || focusedRowRemove == id
        return HStack(spacing: 8) {
            if expanded {
                Button { model.setRowVisible(row, !visible) } label: {
                    Image(systemName: visible ? "eye" : "eye.slash").frame(width: 16, height: 16)
                }
                    .disabled(model.applying || lastVisible)
                    .accessibilityLabel(visibilityLabel)
                    .help(lastVisible ? L10n.text("rows.settings.keepVisibleRow") : visibilityLabel)
                    .focused($focusedRowVisibility, equals: id)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
            Button { confirmRemoveRow(row) } label: { Image(systemName: "trash").frame(width: 16, height: 16) }
                .disabled(model.draft.rows.count == 1 || model.applying)
                .accessibilityLabel(removeLabel).help(removeLabel)
                .focused($focusedRowRemove, equals: id)
                .onHover { if $0 { hoveredRowActions = id } }
        }
        .accessibilityElement(children: .contain)
        // The stable row header tracks the pointer while this group's width animates.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(id)) } action: { rowActionFrames[id] = $0 }
    }

    private func dropTarget(in row: Int, before key: String? = nil) -> MenuBarItemDropTarget {
        MenuBarItemDropTarget(session: itemDrag, enabled: canEditRows, viewport: rowViewport) {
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
