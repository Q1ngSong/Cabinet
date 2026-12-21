import SwiftUI

struct AppearancePicker: View {
    @Binding var selection: String
    @ViewState private var hovered: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        HStack(spacing: 4) {
            Text(L10n.text("settings.appearance"))
            Spacer(minLength: 12)
            ForEach(["system", "light", "dark"], id: \.self) { choice in
                let selected = selection == choice
                let title = L10n.text("settings." + choice)
                let hovering = hovered == choice
                let fill = selected ? Color.accentColor.opacity(0.13) : .primary.opacity(hovering ? 0.06 : 0)
                Button { selection = choice } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            preview(dark: choice == "dark")
                            if choice == "system" {
                                preview(dark: true).mask {
                                    HStack(spacing: 0) { Color.clear; Color.black }
                                }
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 3.5))
                        Text(title).font(.system(size: 12, weight: .medium))
                            .foregroundStyle(selected || hovering ? .primary : .secondary)
                    }
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(fill, in: shape)
                    .overlay(shape.stroke(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                    .contentShape(shape)
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? choice : nil }
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .frame(minHeight: 42)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("settings.appearance"))
    }

    private func preview(dark: Bool) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 1) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 1.5, height: 1.5)
                    }
                }
                Capsule().fill(.blue.opacity(0.75)).frame(height: 2.5)
                Spacer(minLength: 0)
            }
            .padding(2).frame(width: 11.5)
            .background(Color(white: dark ? 0.20 : 0.90))
            VStack(alignment: .leading, spacing: 2) {
                Capsule().fill(.primary.opacity(0.5)).frame(width: 9, height: 1.5)
                ForEach(0..<2) { _ in Capsule().fill(.primary.opacity(0.12)).frame(height: 2) }
            }.padding(2.5)
        }
        .frame(width: 33, height: 18.5)
        .background(Color(white: dark ? 0.13 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
        .frame(width: 42, height: 27)
        .background(dark ? Color(red: 0.14, green: 0.23, blue: 0.37) : Color(red: 0.65, green: 0.80, blue: 0.96))
        .environment(\.colorScheme, dark ? .dark : .light)
    }
}
