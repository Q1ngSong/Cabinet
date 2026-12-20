import SwiftUI

struct CustomItemIcon: Equatable, Codable {
    var name = ""
    var symbol = "folder.fill"
    var tint = 5
    var useAppIcon = true

    // Stored shortcuts refer to these colors by index.
    static let palette: [(label: String, rgb: UInt32)] = [
        ("custom.color.red", 0xff4847), ("custom.color.orange", 0xff922f),
        ("custom.color.yellow", 0xf8bc1c), ("custom.color.green", 0x2ec866),
        ("custom.color.teal", 0x24b5ad), ("custom.color.blue", 0x2185fc),
        ("custom.color.indigo", 0x6559ee), ("custom.color.purple", 0xb25ae5),
        ("custom.color.pink", 0xf54078), ("custom.color.gray", 0x868892)
    ]

    static let glyphs: [(label: String, symbol: String)] = [
        ("custom.icon.folder", "folder.fill"), ("custom.icon.inbox", "tray.fill"),
        ("custom.icon.work", "briefcase.fill"), ("custom.icon.document", "doc.text.fill"),
        ("custom.icon.books", "books.vertical.fill"), ("custom.icon.favorite", "star.fill"),
        ("custom.icon.heart", "heart.fill"), ("custom.icon.home", "house.fill"),
        ("custom.icon.camera", "camera.fill"), ("custom.icon.photo", "photo.fill"),
        ("custom.icon.video", "play.rectangle.fill"), ("custom.icon.music", "music.note"),
        ("custom.icon.film", "film.fill"), ("custom.icon.art", "paintpalette.fill"),
        ("custom.icon.games", "gamecontroller.fill"), ("custom.icon.gift", "gift.fill"),
        ("custom.icon.tools", "hammer.fill"), ("custom.icon.code", "chevron.left.forwardslash.chevron.right"),
        ("custom.icon.terminal", "terminal.fill"), ("custom.icon.cloud", "cloud.fill"),
        ("custom.icon.drive", "externaldrive.fill"), ("custom.icon.archive", "archivebox.fill"),
        ("custom.icon.travel", "airplane"), ("custom.icon.shopping", "cart.fill")
    ]

    static func color(_ index: Int) -> Color {
        let hex = palette[palette.indices.contains(index) ? index : 5].rgb
        return Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    var color: Color { Self.color(tint) }

    func title(_ url: URL) -> String { name.isEmpty ? CustomItem.displayName(url) : name }
}

struct CustomItemMark: View {
    let style: CustomItemIcon
    let size: CGFloat

    var body: some View {
        Circle().fill(style.color.gradient)
            .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
            .overlay {
                Image(systemName: style.symbol).resizable().scaledToFit()
                    .symbolRenderingMode(.monochrome).foregroundStyle(.white)
                    .fontWeight(.medium).frame(width: size * 0.56, height: size * 0.51)
            }
            .frame(width: size, height: size)
    }
}
