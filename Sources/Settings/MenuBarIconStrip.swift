import SwiftUI

/// Both strips fade only the edges with more icons beyond the viewport.
struct IconStripMetrics: Equatable {
    var offset: CGFloat = 0
    var width: CGFloat = 0
    var limit: CGFloat = 0

    var canScrollLeft: Bool { offset > 1 && limit > 1 }
    var canScrollRight: Bool { offset < limit - 1 && limit > 1 }
    var fadeInset: CGFloat { min(0.5, 16 / max(1, width)) }
}

/// Keeps wide original status items reachable without shrinking their pixels.
struct MenuBarIconStrip<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var position = ScrollPosition(x: 0)
    @ViewState private var metrics = IconStripMetrics()

    var body: some View {
        HStack(spacing: 0) {
            arrow(forward: false)
            ScrollView(.horizontal) {
                content
                    .frame(minWidth: metrics.width, minHeight: 48, alignment: .leading)
            }
                .scrollIndicators(.never, axes: .horizontal)
                .scrollPosition($position)
                .onScrollGeometryChange(for: IconStripMetrics.self) { geometry in
                    IconStripMetrics(offset: geometry.contentOffset.x, width: geometry.containerSize.width,
                                     limit: max(0, geometry.contentSize.width - geometry.containerSize.width))
                } action: { _, value in metrics = value }
                .mask {
                    LinearGradient(stops: [
                        .init(color: metrics.canScrollLeft ? .clear : .black, location: 0),
                        .init(color: .black, location: metrics.fadeInset),
                        .init(color: .black, location: 1 - metrics.fadeInset),
                        .init(color: metrics.canScrollRight ? .clear : .black, location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                }
            arrow(forward: true)
        }.frame(height: 48)
    }

    private func arrow(forward: Bool) -> some View {
        let label = L10n.text(forward ? "rows.settings.scrollRight" : "rows.settings.scrollLeft")
        let enabled = forward ? metrics.canScrollRight : metrics.canScrollLeft
        return Button {
            let destination = min(metrics.limit, max(0, metrics.offset + (forward ? 1 : -1) * metrics.width * 0.8))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                position.scrollTo(x: destination)
            }
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(enabled ? 0.85 : 0.35))
                .frame(width: 28, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        // A help modifier on the scroll view takes precedence over each icon's tooltip.
        .help(label + "\n" + L10n.text("rows.settings.scrollHint"))
        .accessibilityLabel(label)
    }
}
