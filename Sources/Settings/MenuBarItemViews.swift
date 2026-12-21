import SwiftUI

extension EnvironmentValues {
    var inventoryDisclosureAnimation: Animation? {
        accessibilityReduceMotion ? nil : .easeInOut(duration: 0.18)
    }
}

struct MenuBarInventoryHeader<Controls: View>: View {
    let title: String
    let count: Int
    @Binding var expanded: Bool
    @ViewBuilder let controls: Controls
    @Environment(\.inventoryDisclosureAnimation) private var disclosureAnimation

    var body: some View {
        let label = L10n.text(expanded ? "rows.settings.collapse" : "rows.settings.expand", title)
        HStack {
            Text(title).font(SettingsTypography.sectionTitle)
            Text("\(count)").font(SettingsTypography.caption).foregroundStyle(.secondary)
            controls
            Spacer()
            Button {
                withAnimation(disclosureAnimation) { expanded.toggle() }
            } label: {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(.secondary).help(label).accessibilityLabel(label)
        }
    }
}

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
    }
}

/// Apply to the Menu itself because macOS can omit overlays inside a menu label.
struct MenuBarItemHints: ViewModifier {
    let model: NativeMenuBarRowsSettingsModel
    let item: MenuBarItem
    var grouped = false
    var assigned = false

    func body(content: Content) -> some View {
        let status = model.itemStatus(item, grouped: grouped)
        return content
            .overlay(alignment: .topLeading) {
                if assigned {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                        .overlay { Circle().strokeBorder(.black.opacity(0.25), lineWidth: 0.5) }
                        .padding(.leading, 22).padding(.top, 2)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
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
            .help(model.help(for: item, showsName: grouped))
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
