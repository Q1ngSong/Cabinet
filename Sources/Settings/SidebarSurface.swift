import SwiftUI

struct SidebarSurface: ViewModifier {
    let tuning: PanelTuning
    @Environment(\.panelAppearance) private var panel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SidebarFinish.radius, style: .circular)
        content.background {
            ZStack {
                panel.sidebar
                if contrast != .increased {
                    SidebarFinish(panel: panel, tuning: tuning, reduceMotion: reduceMotion)
                }
            }
            .clipShape(shape)
            .overlay {
                if contrast == .increased {
                    shape.stroke(.primary.opacity(0.45), lineWidth: 0.6)
                } else if panel.whitePorcelain {
                    shape.strokeBorder(panel.porcelainEdge, lineWidth: 0.5)
                } else {
                    shape.stroke(.primary.opacity(0.14), lineWidth: 0.6)
                }
            }
            .shadow(color: panel.whitePorcelain ? panel.porcelainShadow : .black.opacity(panel.dark ? 0.32 : 0.09),
                    radius: 3, y: 2)
        }
    }
}

private struct SidebarFinish: NSViewRepresentable {
    static let radius: CGFloat = 18
    let panel: PanelAppearance
    var tuning: PanelTuning
    let reduceMotion: Bool

    func makeNSView(context: Context) -> PanelFinishView { PanelFinishView(frame: .zero) }

    func updateNSView(_ view: PanelFinishView, context: Context) {
        var settings = tuning
        if reduceMotion { settings.motion = false }
        view.configure(panel, tuning: settings, radius: Self.radius)
    }
}
