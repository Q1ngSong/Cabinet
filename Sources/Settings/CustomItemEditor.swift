import SwiftUI

struct CustomItemEditor: View {
    static let size = NSSize(width: 420, height: 508)
    @Bindable var draft: CustomItemDraft
    var embedded = false
    @ViewState private var dropping = false

    var body: some View {
        VStack(spacing: embedded ? 8 : 10) {
            if embedded {
                Text(L10n.text(draft.original == nil ? "rows.settings.customAdd" : "rows.settings.customEdit")
                    .trimmingCharacters(in: CharacterSet(charactersIn: "…")))
                    .font(SettingsTypography.sectionTitle)
            }
            preview
            location
            colors
            symbols
            if draft.application {
                Button(L10n.text("rows.settings.customOriginalIcon")) { draft.style.useAppIcon = true }
                    .controlSize(.small).disabled(draft.showsAppIcon)
            }
            Text(draft.error.isEmpty ? L10n.text("rows.settings.customHint") : draft.error)
                .font(SettingsTypography.caption).foregroundStyle(draft.error.isEmpty ? Color.secondary : .orange)
                .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button(L10n.text("workspaces.cancel"), action: draft.finish).keyboardShortcut(.cancelAction)
                Button(L10n.text("rows.settings.customDone")) { draft.save() }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(draft.path.isEmpty)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .frame(width: Self.size.width, height: embedded ? 492 : Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.locale, L10n.locale)
        .dropDestination(for: URL.self) { urls, _ in draft.accept(urls) } isTargeted: { dropping = $0 }
    }

    private var preview: some View {
        let size: CGFloat = embedded ? 54 : 68
        let name = L10n.text("rows.settings.customName")
        let placeholder = draft.url.map(CustomItem.displayName) ?? name
        return VStack(spacing: 6) {
            Group {
                if draft.showsAppIcon, let file = draft.url {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                        .resizable().scaledToFit().frame(width: size, height: size)
                } else {
                    CustomItemMark(style: draft.style, size: size)
                }
            }
            .accessibilityHidden(true)
            TextField("", text: $draft.style.name)
                .overlay {
                    if draft.style.name.isEmpty {
                        Text(placeholder).lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(draft.url == nil ? Color.secondary : .primary)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(name).accessibilityValue(draft.style.name.isEmpty ? placeholder : draft.style.name)
                .font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
                .textFieldStyle(.plain).lineLimit(1).frame(height: 24)
                .help(L10n.text("rows.settings.customNameHint"))
        }
    }

    private var location: some View {
        let hint = draft.application ? "rows.settings.customLaunchHint" : "rows.settings.customPath"
        let placeholder = L10n.text("rows.settings.customPathPrompt")
        let shape = RoundedRectangle(cornerRadius: 12)
        return HStack(spacing: 10) {
            Image(systemName: dropping ? "arrow.down.circle.fill" : draft.application ? "app.fill" : "folder.fill")
                .foregroundStyle(dropping ? Color.accentColor : .secondary).font(.system(size: 17))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text(dropping ? "rows.settings.customRelease" : hint))
                    .font(SettingsTypography.caption).foregroundStyle(.secondary)
                TextField(placeholder, text: $draft.path)
                    .font(.system(size: 12)).textFieldStyle(.plain).lineLimit(1).truncationMode(.middle)
                    .help(draft.url?.path ?? placeholder)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button(L10n.text("rows.settings.customChoose")) { draft.browse() }.controlSize(.small).fixedSize()
        }
        .padding(.horizontal, 13).frame(height: 60)
        .background(shape.fill(dropping ? Color.accentColor.opacity(0.15) : .primary.opacity(0.045)))
        .overlay(shape.strokeBorder(dropping ? .accentColor : Color.secondary.opacity(0.42),
                                    style: StrokeStyle(lineWidth: dropping ? 1.6 : 0.9, dash: [4, 3])))
    }

    private var colors: some View {
        HStack(spacing: 0) {
            ForEach(CustomItemIcon.palette.indices, id: \.self) { index in
                let label = L10n.text(CustomItemIcon.palette[index].label)
                let color = CustomItemIcon.color(index)
                let selected = !draft.showsAppIcon && index == draft.style.tint
                Button {
                    draft.style.tint = index
                    draft.style.useAppIcon = false
                } label: {
                    Circle().fill(color.gradient).frame(width: 24, height: 24)
                        .overlay { if selected { Circle().stroke(color, lineWidth: 2).padding(-4) } }
                        .frame(maxWidth: .infinity).frame(height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(label).help(label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var symbols: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 8) {
            ForEach(CustomItemIcon.glyphs, id: \.symbol) { glyph in
                let label = L10n.text(glyph.label)
                let selected = !draft.showsAppIcon && draft.style.symbol == glyph.symbol
                Button {
                    draft.style.symbol = glyph.symbol
                    draft.style.useAppIcon = false
                } label: {
                    ZStack {
                        Circle().fill(selected ? draft.style.color : .primary.opacity(0.072))
                            .frame(width: 35, height: 35)
                        Image(systemName: glyph.symbol).font(.system(size: 15, weight: .medium))
                            .foregroundStyle(selected ? Color.white : .primary.opacity(0.82))
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(label).accessibilityLabel(label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
