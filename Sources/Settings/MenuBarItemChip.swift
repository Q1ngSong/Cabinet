import SwiftUI

/// The inventory and the rows share artwork, placement hints and offline styling.
struct MenuBarItemChip: View {
    let model: NativeMenuBarRowsSettingsModel
    let item: MenuBarItem
    var showsName = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let iconSize: CGFloat = showsName || !MenuBarSystemIcons.isSystemItem(item) ? 24 : 18
        // A remembered icon whose app is not detected now is drawn faded, apart from live ones.
        let offline = model.isOffline(item)
        return HStack(spacing: 6) {
            Group {
                if let image = model.image(for: item) {
                    ItemArtwork(image: image, colorScheme: colorScheme).equatable()
                        .scaledToFit().frame(width: iconSize, height: iconSize)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "app").font(.system(size: iconSize)).frame(width: 24, height: 24)
                }
            }
            .saturation(offline ? 0 : 1)
            .opacity(offline ? 0.4 : 1)
            if showsName {
                Text(model.shortName(for: item)).font(SettingsTypography.caption).lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading).fixedSize(horizontal: true, vertical: false)
            }
        }
        .foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MenuBarItemName.isLiveActivity(item) || NativeMenuExtra.identify(item) != nil
            ? model.shortName(for: item) : item.title)
        .accessibilityValue(model.itemStatus(item))
        .help(model.help(for: item, showsName: showsName))
    }
}

struct MenuBarItemBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return Group {
            if colorScheme == .dark {
                Color.white.opacity(0.025)
                    .glassEffect(.regular, in: shape)
                    .clipShape(shape)
                    .shadow(color: .black.opacity(0.12), radius: 3, x: 0, y: 1)
            } else {
                shape.fill(Color.primary.opacity(0.025))
                    .overlay {
                        shape.strokeBorder(Color.primary.opacity(0.045), lineWidth: 0.5)
                    }
            }
        }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
