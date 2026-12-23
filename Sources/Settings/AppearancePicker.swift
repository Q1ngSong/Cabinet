import SwiftUI

struct AppearancePicker: View {
    @Binding var selection: String
    @Binding var material: PanelMaterial
    @Binding var tuning: PanelTuning
    @Environment(\.panelAppearance) private var panel
    @ViewState private var hovered: String?

    var body: some View {
        modePicker
        MaterialPicker(material: $material, tuning: $tuning)
    }

    private var modePicker: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let accent = Color(nsColor: panel.accent)
        return HStack(spacing: 4) {
            Text(L10n.text("settings.color"))
            Spacer(minLength: 12)
            ForEach(["light", "dark", "system"], id: \.self) { choice in
                let selected = selection == choice
                let title = L10n.text("settings." + choice)
                let hovering = hovered == choice
                let fill = selected ? accent.opacity(0.13) : .primary.opacity(hovering ? 0.06 : 0)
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
                    .overlay(shape.stroke(selected ? accent : .clear, lineWidth: 1.5))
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
        .accessibilityLabel(L10n.text("settings.color"))
    }

    private func preview(dark: Bool) -> some View {
        let choice = PanelAppearance(material: material, dark: dark)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 1) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 1.5, height: 1.5)
                    }
                }
                Capsule().fill(Color(nsColor: choice.accent).opacity(0.75)).frame(height: 2.5)
                Spacer(minLength: 0)
            }
            .padding(2).frame(width: 11.5)
            .background(choice.sidebar)
            VStack(alignment: .leading, spacing: 2) {
                Capsule().fill(.primary.opacity(0.5)).frame(width: 9, height: 1.5)
                ForEach(0..<2) { _ in Capsule().fill(.primary.opacity(0.12)).frame(height: 2) }
            }.padding(2.5)
        }
        .frame(width: 33, height: 18.5)
        .background(choice.shell)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
        .frame(width: 42, height: 27)
        .background(previewBackground(choice))
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    private func previewBackground(_ choice: PanelAppearance) -> Color {
        switch material {
        case .porcelain: choice.swatch(0xe9c2aa, 0x604338)
        case .titanium: choice.swatch(0xbec8d4, 0x49525e)
        case .classic: choice.swatch(0xa6ccf5, 0x243b5e)
        }
    }
}

private struct MaterialPicker: View {
    @Binding var material: PanelMaterial
    @Binding var tuning: PanelTuning
    @ViewState private var expanded = false
    @Environment(\.panelAppearance) private var panel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let title = L10n.text("settings.appearance")
        HStack {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { expanded.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Text(title)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(L10n.text(expanded ? "settings.expanded" : "settings.collapsed"))
            Spacer()
            Picker(title, selection: $material) {
                ForEach(PanelMaterial.allCases, id: \.self) { choice in
                    Text(L10n.text(choice.titleKey)).tag(choice)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        if expanded { controls.transition(.opacity) }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Grid(horizontalSpacing: 14, verticalSpacing: 12) {
                level("settings.titaniumGrain", $tuning.grain, PanelTuning.grainRange)
                    .disabled(panel.material != .titanium)
                level("settings.reflection", $tuning.reflection, PanelTuning.lightRange)
                level("settings.rim", $tuning.rim, PanelTuning.lightRange)
            }
            .disabled(!panel.material.usesFinish || contrast == .increased)
            HStack {
                let label = L10n.text("settings.followPointer")
                Text(label).accessibilityHidden(true)
                Spacer()
                Toggle(label, isOn: $tuning.motion)
                    .controlSize(.small).labelsHidden().fixedSize()
                    .accessibilityLabel(label)
                    .accessibilityAction { tuning.motion.toggle() }
            }
            .disabled(!panel.material.usesFinish || reduceMotion || contrast == .increased)
            if contrast == .increased || reduceMotion {
                Text(L10n.text(contrast == .increased ? "settings.highContrast" : "settings.reduceMotion"))
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 16) {
                let label = L10n.text("settings.rowNumbers")
                Text(label).accessibilityHidden(true)
                Spacer()
                HStack(spacing: 0) {
                    position(left: true)
                    position(left: false)
                }
                .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityElement(children: .contain).accessibilityLabel(label)
                Button(L10n.text("tray.style.reset")) { tuning = PanelTuning() }
                    .disabled(tuning == PanelTuning())
            }
        }
        .padding(.vertical, 8)
    }

    private func position(left: Bool) -> some View {
        let selected = left == tuning.numberOnLeft
        let title = L10n.text(left ? "settings.left" : "settings.topRight")
        return Button { tuning.numberOnLeft = left } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? .primary : .secondary)
                .frame(minWidth: 68, minHeight: 24)
                .background { if selected { SettingsCard(selected: true, radius: 7) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func level(_ key: String, _ value: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        let label = L10n.text(key)
        let text = "\(value.wrappedValue)%"
        let slider = Binding<Double>(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0) })
        return GridRow {
            Text(label).gridColumnAlignment(.leading).accessibilityHidden(true)
            Slider(value: slider, in: Double(range.lowerBound)...Double(range.upperBound), step: 5)
                .controlSize(.small).accessibilityLabel(label).accessibilityValue(text)
            Text(text).monospacedDigit().font(.callout).foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing).accessibilityHidden(true)
        }
    }
}
