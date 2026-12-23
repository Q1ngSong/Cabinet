import SwiftUI

/// Use SwiftUI's public property wrapper when Command Line Tools lack SwiftUIMacros.
typealias ViewState<Value> = SwiftUI.State<Value>

/// Shared typography for Cabinet's native forms and custom settings pages.
public enum SettingsTypography {
    public static let brand: Font = .system(size: 14, weight: .semibold)
    public static let sidebarItem: Font = .system(size: 13.5)
    public static let pageTitle: Font = .system(size: 20, weight: .semibold)
    public static let sectionTitle: Font = .system(size: 13, weight: .semibold)
    public static let body: Font = .system(size: 13)
    public static let caption: Font = .system(size: 11)
}

private struct PanelMaterialKey: EnvironmentKey {
    static let defaultValue = PanelMaterial.porcelain
}

extension EnvironmentValues {
    var panelMaterial: PanelMaterial {
        get { self[PanelMaterialKey.self] }
        set { self[PanelMaterialKey.self] = newValue }
    }

    var panelAppearance: PanelAppearance { PanelAppearance(material: panelMaterial, dark: colorScheme == .dark) }
}

extension PanelAppearance {
    var porcelainEdge: Color { Color(nsColor: surface).opacity(0.35) }
    var porcelainShadow: Color { Color(red: 0.65, green: 0.42, blue: 0.24).opacity(0.12) }

    func swatch(_ light: UInt32, _ night: UInt32) -> Color { Color(nsColor: color(light, night)) }

    @ViewBuilder var shell: some View {
        switch material {
        case .classic:
            swatch(0xfcfcfe, 0x1f1f21)
        case .porcelain:
            LinearGradient(colors: [swatch(0xfcfaf7, 0x1e1e20), swatch(0xf8f5f0, 0x171719)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case .titanium:
            LinearGradient(colors: [swatch(0xf2f4f7, 0x18181a), swatch(0xfcfdfe, 0x17181a), swatch(0xf6f7fa, 0x151618)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    @ViewBuilder var sidebar: some View {
        switch material {
        case .classic:
            swatch(0xf4f4f6, 0x18181b)
        case .porcelain:
            LinearGradient(colors: [swatch(0xffffff, 0x323234), swatch(0xfffdf8, 0x242426),
                                    swatch(0xfbf9f4, 0x1e1e20), swatch(0xfffdf9, 0x222224)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case .titanium:
            LinearGradient(colors: [swatch(0xdfe3e8, 0x27282b), swatch(0xf5f6f8, 0x36373a), swatch(0xeaecef, 0x1b1c20)],
                           startPoint: dark ? .topLeading : .leading, endPoint: dark ? .bottomTrailing : .trailing)
        }
    }

    var navigationSelection: LinearGradient {
        LinearGradient(colors: [Color(nsColor: raisedTop), Color(nsColor: selected)],
                       startPoint: .top, endPoint: .bottom)
    }
}

struct SettingsCard: View {
    var selected = false
    var radius: CGFloat = 15
    @Environment(\.panelAppearance) private var panel
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let peak = panel.whitePorcelain ? panel.porcelainEdge : Color.white.opacity(panel.dark ? 0.4 : 1)
        let shadow = panel.porcelain ? panel.swatch(0x5c3929, 0x000000) : panel.swatch(0x192234, 0x000000)
        let lowerEdge = panel.whitePorcelain ? panel.porcelainEdge : Color.black.opacity(0.09)
        let edge = LinearGradient(colors: [peak, .white.opacity(0.09), lowerEdge],
                                  startPoint: .top, endPoint: .bottom)
        shape.fill(Color(nsColor: panel.surface))
            .overlay { if selected { shape.fill(panel.navigationSelection) } }
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.primary.opacity(0.62), lineWidth: 1)
                } else if selected {
                    shape.strokeBorder(edge, lineWidth: 0.8)
                } else {
                    shape.strokeBorder(panel.whitePorcelain ? panel.porcelainEdge : .primary.opacity(0.11),
                                       lineWidth: 0.6)
                }
            }
            .shadow(color: shadow.opacity(selected ? (panel.dark ? 0.55 : 0.19) : (panel.dark ? 0.15 : 0.045)),
                    radius: selected ? 1.4 : 1, y: 1)
            .shadow(color: shadow.opacity(selected ? (panel.dark ? 0.4 : 0.16) : 0), radius: 4, y: 3)
            .allowsHitTesting(false)
    }
}

public extension View {
    /// One baseline for settings text and controls, including pages that do not use Form.
    func settingsPageStyle() -> some View {
        font(SettingsTypography.body)
            .controlSize(.regular)
            .scrollContentBackground(.hidden)
    }

    /// The common page template, with no list column, for native grouped forms.
    func settingsFormStyle() -> some View {
        SettingsPageTemplate { formStyle(.grouped) }
    }

    /// The grouped surface for custom settings content that cannot live in a native Form row.
    func settingsGroupSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return background(Color(nsColor: .controlBackgroundColor).opacity(0.65), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.07), lineWidth: 0.5))
            .clipShape(shape)
    }
}

private struct SettingsCompactLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Set by the settings shell from the space left after navigation.
    var settingsCompactLayout: Bool {
        get { self[SettingsCompactLayoutKey.self] }
        set { self[SettingsCompactLayoutKey.self] = newValue }
    }
}
