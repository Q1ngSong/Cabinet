import SwiftUI

extension View {
    func settingsPreviewSurface(cornerRadius: CGFloat = 12) -> some View {
        modifier(SettingsPreviewSurface(cornerRadius: cornerRadius))
    }
}

private struct SettingsPreviewSurface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewState private var hovered = false
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    func body(content: Content) -> some View {
        surface(content)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.25), .white.opacity(0.62)],
                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
            .overlay(shape.inset(by: 2).strokeBorder(.white.opacity(hovered ? 0.45 : 0.23), lineWidth: 0.7))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(hovered ? 0.14 : 0), .clear],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.2), value: hovered)
            .shadow(color: Color(red: 0.08, green: 0.14, blue: 0.34).opacity(0.25), radius: 10, y: 6)
    }

    @ViewBuilder private func surface(_ content: Content) -> some View {
        if reduceTransparency {
            content.background(.background, in: shape)
        } else {
            content
                .background(LinearGradient(colors: [.white.opacity(colorScheme == .dark ? 0.1 : 0.2), .white.opacity(0.04)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
                .glassEffect(.clear, in: shape)
        }
    }
}
