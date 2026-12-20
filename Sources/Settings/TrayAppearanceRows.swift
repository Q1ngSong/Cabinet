import SwiftUI

/// The tray's frost for the current theme. The open tray repaints as the value changes.
/// Not shown while `MenuBarTrayStyle.offersFrost` is off.
struct TrayAppearanceRows: View {
    @AppStorage(MenuBarTrayStyle.glass.frostKey) private var glassFrost = MenuBarTrayStyle.glass.defaultFrost
    @AppStorage(MenuBarTrayStyle.darkGlass.frostKey) private var darkFrost = MenuBarTrayStyle.darkGlass.defaultFrost
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    /// Settings shows the theme's appearance, so this is the glass the tray uses.
    private var style: MenuBarTrayStyle { .current(dark: colorScheme == .dark) }
    /// Light and dark keep their own frost, so switching the theme restores what was set for it.
    private var frost: Binding<Double> { style.dark ? $darkFrost : $glassFrost }

    var body: some View {
        Group {
            HStack {
                Text(L10n.text("tray.style.frost"))
                Spacer(minLength: 12)
                // Continuous, with a fixed-width value, so the knob follows the pointer without snapping.
                Slider(value: frost, in: 0...1)
                    .frame(width: 180)
                    .accessibilityLabel(L10n.text("tray.style.frost"))
                    .accessibilityValue(valueText)
                Text(valueText)
                    .monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
            HStack(alignment: .top) {
                Text(L10n.text(reduceTransparency || contrast == .increased ? "tray.style.solidNote" : "tray.style.hint"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Button(L10n.text("tray.style.reset")) { frost.wrappedValue = style.defaultFrost }
                    .disabled(frost.wrappedValue == style.defaultFrost)
            }
        }
    }

    private var valueText: String {
        frost.wrappedValue >= 1 ? L10n.text("tray.style.solid") : "\(Int((frost.wrappedValue * 100).rounded()))%"
    }
}
