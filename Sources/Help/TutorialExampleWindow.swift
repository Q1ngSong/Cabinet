import SwiftUI

/// A local illustration for the practice menu bar. No document URLs or running apps are involved.
struct TutorialExampleWindow: View {
    let item: TutorialShortcuts.Item
    let close: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            switch item {
            case .calculator: calculator
            case .shared: finder
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .background(scheme == .dark ? Color(white: 0.145) : Color(white: 0.98))
        .overlay(alignment: .topLeading) { windowButtons }
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.18)))
    }

    private var windowButtons: some View {
        HStack(spacing: 6) {
            Button(action: close) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 10, height: 10)
                    .padding(6).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(-6)
            .accessibilityLabel(L10n.text("help.close"))
            Circle().fill(.yellow).frame(width: 10, height: 10)
            Circle().fill(.green).frame(width: 10, height: 10)
        }
        .padding(13)
    }

    private var calculator: some View {
        let keys = [["⌫", "AC", "%", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "−"],
                    ["1", "2", "3", "+"], ["±", "0", ".", "="]]
        return VStack(spacing: 5) {
            HStack {
                Image(systemName: "clock.arrow.circlepath").font(.caption)
                Spacer()
                Text("0").font(.system(size: 36, weight: .light))
            }.padding(.horizontal, 9)
            ForEach(keys.indices, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(keys[row].indices, id: \.self) { column in
                        let tint = column == 3 ? Color.orange : Color.primary.opacity(row == 0 ? 0.23 : 0.10)
                        Text(verbatim: keys[row][column])
                            .font(.system(size: column == 3 ? 22 : 16, weight: .medium))
                            .foregroundStyle(column == 3 ? Color.white : Color.primary)
                            .frame(width: 38, height: 33)
                            .background(tint.gradient, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.7))
                    }
                }
            }
        }
        .padding(.top, 24).padding(.bottom, 10).padding(.horizontal, 10)
    }

    private var finder: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 15) {
                Label(L10n.text("tutorial.desktop"), systemImage: "desktopcomputer")
                Label(L10n.text("tutorial.downloads"), systemImage: "arrow.down.circle")
                Label(item.name, systemImage: "folder.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6).background(.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
                    .padding(.horizontal, -6)
                Spacer()
            }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.primary)
            .padding(.horizontal, 14).padding(.top, 52).frame(width: 128)
            .background(Color.blue.opacity(0.09))
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 13) {
                    Image(systemName: "chevron.left")
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    Text(item.name).font(.headline)
                    Spacer()
                    Image(systemName: "square.grid.2x2")
                    Image(systemName: "magnifyingglass")
                }
                .padding(.horizontal, 17).frame(height: 45)
                Divider()
                HStack(alignment: .top, spacing: 0) {
                    sampleFolder("tutorial.projects")
                    sampleFolder("tutorial.photos")
                    sampleFolder("tutorial.documents")
                }
                .padding(.top, 23).padding(.horizontal, 10)
                Spacer()
            }
        }
        .frame(width: 462, height: 216)
    }

    private func sampleFolder(_ key: String) -> some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(for: .folder)).resizable().frame(width: 58, height: 58)
            Text(L10n.text(key)).font(.system(size: 12)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
