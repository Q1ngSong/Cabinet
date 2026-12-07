import SwiftUI

struct MenuBarIconPicker: View {
    @AppStorage(MenuBarIconStyle.preferenceKey) private var selected: MenuBarIconStyle = .drawers
    @Environment(\.isEnabled) private var isEnabled
    @ViewState private var expanded = false

    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 7) {
                Image(nsImage: selected.image).renderingMode(.template).frame(width: 18, height: 18)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }.padding(.horizontal, 4)
        }
        .accessibilityLabel(L10n.text("rows.settings.iconPicker"))
        .help(L10n.text(isEnabled ? "rows.settings.iconPicker" : "rows.settings.iconHiddenHint"))
        .onChange(of: isEnabled) { _, enabled in if !enabled { expanded = false } }
        .popover(isPresented: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("rows.settings.iconPicker")).font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 6), count: 5), spacing: 6) {
                    ForEach(MenuBarIconStyle.allCases) { icon in
                        Button { selected = icon; expanded = false } label: {
                            Image(nsImage: icon.image).renderingMode(.template)
                                .frame(width: 38, height: 34)
                                .background(.primary.opacity(selected == icon ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7))
                        }.buttonStyle(.plain).help(icon.title).accessibilityLabel(icon.title)
                            .accessibilityAddTraits(selected == icon ? .isSelected : [])
                    }
                }
            }.padding(16)
        }
    }
}
