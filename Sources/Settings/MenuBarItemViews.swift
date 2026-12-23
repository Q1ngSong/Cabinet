import SwiftUI

/// The inventory and the rows share artwork, placement hints and offline styling.
struct MenuBarItemChip: View {
    let model: NativeMenuBarRowsSettingsModel
    let item: MenuBarItem
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let iconSize: CGFloat = MenuBarSystemIcons.isSystemItem(item) ? 19 : 28
        // A remembered icon whose app is not detected now is drawn faded, apart from live ones.
        let offline = model.isOffline(item)
        return Group {
            if let image = model.image(for: item) {
                ItemArtwork(image: image, colorScheme: colorScheme).equatable()
                    .scaledToFit().frame(width: iconSize, height: iconSize)
                    .frame(width: 28, height: 28)
            } else {
                Image(systemName: "app").font(.system(size: iconSize)).frame(width: 28, height: 28)
            }
        }
        .saturation(offline ? 0 : 1)
        .opacity(offline ? 0.4 : 1)
        .foregroundStyle(.primary).padding(.horizontal, 4).padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MenuBarItemName.isLiveActivity(item) || NativeMenuExtra.identify(item) != nil
            ? model.shortName(for: item) : item.title)
    }
}

/// Apply to the Menu itself because macOS can omit overlays inside a menu label.
struct MenuBarItemHints: ViewModifier {
    let model: NativeMenuBarRowsSettingsModel
    let item: MenuBarItem
    var grouped = false
    var assigned = false
    var nameShownInline = false

    func body(content: Content) -> some View {
        let status = model.itemStatus(item, grouped: grouped)
        let help = model.help(for: item, showsName: grouped)
        let name = model.shortName(for: item)
        let decorated = content
            .overlay(alignment: .bottomLeading) {
                if model.locationWarnings.contains(item, grouped: grouped) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(.black, .yellow)
                        .font(.system(size: 12, weight: .semibold))
                        .shadow(color: .black.opacity(0.35), radius: 1)
                        .padding(.leading, 2).padding(.bottom, 1)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityValue(assigned ? status + ". " + L10n.text("rows.settings.assigned") : status)
        if nameShownInline {
            decorated.accessibilityHint(help)
        } else {
            decorated.help(grouped && !help.hasPrefix(name) ? name + "\n" + help : help)
        }
    }
}

/// Reuse the tinted artwork while scrolling or hovering over adjacent items.
private struct ItemArtwork: View, Equatable {
    let image: CGImage
    let colorScheme: ColorScheme

    var body: some View {
        let tinted = MenuBarTrayView.templateImage(image, color: colorScheme == .dark ? .white : .black)
        Image(decorative: tinted ?? image, scale: 2).resizable()
    }
}
