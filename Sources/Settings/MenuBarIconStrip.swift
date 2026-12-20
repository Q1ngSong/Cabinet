import SwiftUI

/// Keeps wide original status items reachable without shrinking their pixels.
struct MenuBarIconStrip<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var position = ScrollPosition(x: 0)
    @ViewState private var metrics = Metrics()

    private struct Metrics: Equatable {
        var offset: CGFloat = 0
        var width: CGFloat = 0
        var limit: CGFloat = 0
    }

    var body: some View {
        HStack(spacing: 0) {
            arrow(forward: false)
            ScrollView(.horizontal) {
                content
                    .frame(minWidth: metrics.width, minHeight: 48, alignment: .leading)
            }
                .scrollIndicators(.never, axes: .horizontal)
                .scrollPosition($position)
                .onScrollGeometryChange(for: Metrics.self) { geometry in
                    Metrics(offset: geometry.contentOffset.x, width: geometry.containerSize.width,
                            limit: max(0, geometry.contentSize.width - geometry.containerSize.width))
                } action: { _, value in metrics = value }
            arrow(forward: true)
        }.frame(height: 48)
    }

    private func arrow(forward: Bool) -> some View {
        let label = L10n.text(forward ? "rows.settings.scrollRight" : "rows.settings.scrollLeft")
        let enabled = forward ? metrics.offset < metrics.limit - 1 : metrics.offset > 1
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
