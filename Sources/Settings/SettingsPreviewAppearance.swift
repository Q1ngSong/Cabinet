import SwiftUI

/// Preview backdrop for the fixed light and dark Liquid Glass appearance.
struct SettingsPreviewBackdrop: View {
    let animates: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { room in
            ZStack {
                LinearGradient(colors: [color(0x4B75C9), color(0x7798DD), color(0x8582CC)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [color(0xB3A7FF), .clear], center: UnitPoint(x: 0.83, y: 0.1),
                               startRadius: 0, endRadius: room.size.width * 0.55)
                RadialGradient(colors: [color(0x506BB9), .clear], center: UnitPoint(x: 0.18, y: 0.9),
                               startRadius: 0, endRadius: room.size.width * 0.7)
                SettingsPreviewFolds(animates: animates && !reduceMotion)
                if colorScheme == .dark { Color(red: 0.03, green: 0.035, blue: 0.15).opacity(0.36) }
            }
        }
        .clipped().accessibilityHidden(true).allowsHitTesting(false)
    }

    private func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The original fold contour is shared with the Core Animation path morph.
struct SettingsPreviewFold: Shape {
    var phase: Double

    func path(in rect: CGRect) -> Path {
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: point(-0.24, 0.66 + phase * 0.12))
        path.addCurve(to: point(1.18, 0.07),
                      control1: point(0.43, 1.60 - phase * 0.25),
                      control2: point(0.46, -0.66 + phase * 0.30))
        path.addLine(to: point(1.18, 0.53))
        path.addCurve(to: point(-0.24, 1.08),
                      control1: point(0.52, -0.12 + phase * 0.22),
                      control2: point(0.60, 1.72 - phase * 0.18))
        path.closeSubpath()
        return path
    }
}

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
