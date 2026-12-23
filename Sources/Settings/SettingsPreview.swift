import SwiftUI

struct SettingsPreview<Content: View>: View {
    let height: CGFloat
    let tuning: PanelTuning
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .modifier(SidebarSurface(tuning: tuning))
            .padding(.vertical, 6)
    }
}
