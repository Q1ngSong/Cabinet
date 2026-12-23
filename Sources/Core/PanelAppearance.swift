import AppKit

/// Material and the system's light/dark preference are independent.
enum PanelMaterial: String, CaseIterable {
    case porcelain, titanium, classic

    var titleKey: String {
        switch self {
        case .porcelain: "settings.porcelain"
        case .titanium: "settings.titanium"
        case .classic: "settings.classic"
        }
    }

    var usesFinish: Bool { self != .classic }

    static let preferenceKey = "panelMaterial"

    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .porcelain
    }
}

struct PanelAppearance: Hashable {
    let material: PanelMaterial
    let dark: Bool

    var porcelain: Bool { material == .porcelain }
    var whitePorcelain: Bool { porcelain && !dark }

    var surface: NSColor {
        tone(porcelain: (0xfdfbf8, 0x272628), titanium: (0xfafbfc, 0x212224), classic: (0xf6f7fa, 0x272a30))
    }
    var selected: NSColor {
        tone(porcelain: (0xfffaf5, 0x3c3836), titanium: (0xfdfdff, 0x414245), classic: (0xe3edfc, 0x383f48))
    }
    var raisedTop: NSColor {
        tone(porcelain: (0xffffff, 0x595453), titanium: (0xffffff, 0x646567), classic: (0xf0f5ff, 0x505761))
    }
    var ink: NSColor {
        tone(porcelain: (0x2a2623, 0xfffaf5), titanium: (0x202124, 0xf6f6f5), classic: (0x202631, 0xf2f4f8))
    }
    var secondary: NSColor {
        tone(porcelain: (0x69615b, 0xc6c2bf), titanium: (0x55565a, 0xcecece), classic: (0x515e70, 0xc4cbd6))
    }
    var accent: NSColor {
        tone(porcelain: (0xb9461c, 0xffad7c), titanium: (0x35373c, 0xf3f3f4), classic: (0x2868ca, 0xc2d0e7))
    }

    private func tone(porcelain: (UInt32, UInt32), titanium: (UInt32, UInt32), classic: (UInt32, UInt32)) -> NSColor {
        let pair = switch material {
        case .porcelain: porcelain
        case .titanium: titanium
        case .classic: classic
        }
        return color(pair.0, pair.1)
    }

    func color(_ light: UInt32, _ night: UInt32) -> NSColor {
        let rgb = dark ? night : light
        return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                       green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

/// Shared by the settings sidebar and the tray. Expansion belongs to the settings view only.
struct PanelTuning: Equatable {
    static let preferenceKey = "panelTuning"
    static let grainRange = 0...165
    static let lightRange = 30...145
    var grain = 100
    var reflection = 100
    var rim = 100
    var motion = true
    var numberOnLeft = true

    static func load(from defaults: UserDefaults = .standard) -> Self {
        let stored = defaults.dictionary(forKey: preferenceKey) ?? [:]
        func percent(_ key: String, _ range: ClosedRange<Int>, _ fallback: Int) -> Int {
            guard let raw = stored[key] as? Int else { return fallback }
            let value = min(range.upperBound, max(range.lowerBound, raw))
            return (value + 2) / 5 * 5
        }
        var result = Self()
        result.grain = percent("grain", grainRange, result.grain)
        result.reflection = percent("reflection", lightRange, result.reflection)
        result.rim = percent("rim", lightRange, result.rim)
        result.motion = stored["motion"] as? Bool ?? result.motion
        result.numberOnLeft = stored["numberOnLeft"] as? Bool ?? result.numberOnLeft
        return result
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(["grain": grain, "reflection": reflection, "rim": rim,
                      "motion": motion, "numberOnLeft": numberOnLeft], forKey: Self.preferenceKey)
    }
}
