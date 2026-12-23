import SwiftUI

struct MenuBarIconDisclosure: View {
    let model: NativeMenuBarRowsSettingsModel
    @Binding var state: MenuBarInventoryState
    let itemDrag: MenuBarItemDragSession
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            state.expanded.toggle()
            if !state.expanded {
                state.searchVisible = false
                model.search = ""
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(state.isOpen ? 90 : 0))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: state.isOpen)
                Text(L10n.text("rows.settings.library")).fixedSize()
            }
            .font(.system(size: 13.5, weight: .semibold))
            .padding(.horizontal, 6).frame(height: 31)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.text(state.isOpen ? "rows.settings.collapse" : "rows.settings.expand"))
        .background {
            if !state.isOpen && isActive {
                Button(L10n.text("rows.settings.openSearch")) {
                    state.expanded = true
                    state.searchVisible = true
                }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
            }
        }
        .modifier(MenuBarShortcutDrop(model: model, state: $state, itemDrag: itemDrag,
                                      isActive: isActive, area: .disclosure))
    }
}

struct MenuBarShortcutDrop: ViewModifier {
    let model: NativeMenuBarRowsSettingsModel
    @Binding var state: MenuBarInventoryState
    let itemDrag: MenuBarItemDragSession
    let isActive: Bool
    let area: MenuBarInventoryState.DropArea

    private var enabled: Bool {
        isActive && !model.applying && model.shortcutEditor == nil && itemDrag.item == nil
    }

    func body(content: Content) -> some View {
        content.dropDestination(for: URL.self) { urls, _ in
            let accepted = enabled && model.acceptCustomDrop(urls)
            state.finishDrop(accepted: accepted)
            if accepted { model.search = "" }
            return accepted
        } isTargeted: { active in
            state.target(area, active: active && enabled)
        }
    }
}

struct MenuBarIconToolbar: View {
    @Bindable var model: NativeMenuBarRowsSettingsModel
    @Binding var state: MenuBarInventoryState
    let isActive: Bool
    let isFiltering: Bool
    let detail: String
    @Environment(\.colorScheme) private var scheme
    @ViewState private var addHovered = false
    @FocusState private var addFocused: Bool
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                tab(.discovered, title: "rows.settings.inventory")
                tab(.custom, title: "rows.settings.customInventory")
            }
            .padding(2)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
            if state.visibleSource == .custom && !isFiltering { addShortcut }
            Spacer(minLength: 0)
            if state.searchVisible && !state.receiving {
                TextField(L10n.text("rows.settings.search"), text: $model.search)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 214)
                    .focused($searchFocused)
                    .onExitCommand { setSearch(false) }
                    .task {
                        await Task.yield()
                        if isActive && state.searchVisible { searchFocused = true }
                    }
            } else if !detail.isEmpty {
                Text(detail).font(SettingsTypography.caption).lineLimit(1).foregroundStyle(.secondary)
            }
            searchButton
        }.frame(height: 29)
        .onChange(of: state.visibleSource) { addHovered = false }
        .onChange(of: state.isOpen) { addHovered = false }
    }

    private func tab(_ source: MenuBarInventoryState.Source, title: String) -> some View {
        let selected = state.visibleSource == source && !isFiltering
        return Button {
            setSearch(false)
            state.source = source
        } label: {
            Text(L10n.text(title))
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
                .frame(minWidth: 66, minHeight: 25).padding(.horizontal, 1)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 6).fill(scheme == .dark ? Color(white: 0.26) : .white)
                            .shadow(color: .black.opacity(0.1), radius: 1, y: 0.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var addShortcut: some View {
        let expanded = addHovered || addFocused
        return Button { model.addCustom() } label: {
            HStack(spacing: 0) {
                Image(systemName: "plus.circle").font(.system(size: 15)).frame(width: 29, height: 29)
                if expanded {
                    Text(L10n.text("rows.settings.shortcutPrompt"))
                        .font(SettingsTypography.caption).lineLimit(1)
                        .padding(.trailing, 9).transition(.opacity)
                }
            }
            .foregroundStyle(.secondary)
            .background(.primary.opacity(expanded ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focused($addFocused)
        .accessibilityLabel(L10n.text("rows.settings.customAdd"))
        .disabled(model.applying)
        .onHover { addHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: expanded)
    }

    private var searchButton: some View {
        let open = state.searchVisible && !state.receiving
        let label = L10n.text(open ? "rows.settings.closeSearch" : "rows.settings.openSearch")
        return Button { setSearch(!open) } label: {
            Image(systemName: open ? "xmark.circle.fill" : "magnifyingglass").font(.system(size: 14))
                .frame(width: 29, height: 29).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary)
        .keyboardShortcut("f", modifiers: .command)
        .disabled(!isActive)
        .accessibilityLabel(label).help(label)
    }

    private func setSearch(_ open: Bool) {
        state.searchVisible = open
        if open {
            state.expanded = true
        } else {
            model.search = ""
            searchFocused = false
        }
    }
}
