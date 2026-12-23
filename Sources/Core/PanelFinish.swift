import CoreGraphics
import Foundation

/// Two lighting angles share the same grain. Pointer movement only crossfades the finished images.
struct PanelFinish: Equatable {
    let appearance: PanelAppearance
    let width: Int
    let height: Int
    private let radius: Float
    private let grain: Float
    private let sun: Float
    private let rim: Float

    init(_ appearance: PanelAppearance, tuning: PanelTuning, size: CGSize, radius: CGFloat) {
        self.appearance = appearance
        width = Int((min(512, max(1, size.width)) * 2).rounded())
        height = Int((min(1600, max(2, size.height)) * 2).rounded())
        self.radius = Float(radius)
        grain = appearance.material == .titanium ? Float(tuning.grain) / 100 : 0
        sun = Float(tuning.reflection) / 100
        rim = Float(tuning.rim) / 100
    }

    struct Images {
        let left: CGImage
        let right: CGImage
        var bytes: Int { left.bytesPerRow * left.height * 2 }
    }

    func render() -> Images? {
        guard appearance.material.usesFinish else { return nil }
        let texture = grain > 0 ? titaniumGrain() : []
        var left = [UInt32](repeating: 0, count: width * height)
        var right = left
        for row in 0..<height {
            if Task.isCancelled { return nil }
            let posY = (Float(row) + 0.5) / 2
            let vertical = posY * 2 / Float(height)
            let top = bell((vertical + 0.02) / 0.19)
            let bottom = bell((vertical - 0.99) / 0.2)
            for column in 0..<width {
                let offset = row * width + column
                let posX = (Float(column) + 0.5) / 2
                let point = Sample(unitX: posX * 2 / Float(width), unitY: vertical, top: top, bottom: bottom,
                                   edge: edge(at: posX, posY: posY),
                                   fleck: texture.isEmpty ? 0 : texture[offset] * grain)
                left[offset] = pixel(point, angle: -1)
                right[offset] = pixel(point, angle: 1)
            }
        }
        guard let first = image(left), let second = image(right) else { return nil }
        return Images(left: first, right: second)
    }

    private func image(_ pixels: [UInt32]) -> CGImage? {
        let data = pixels.withUnsafeBytes { Data($0) }
        guard let source = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private struct Edge {
        let depth: Float
        let facing: Float
        let side: Float
    }

    /// Distance to the rounded perimeter and its normal relative to the light above the left corner.
    private func edge(at posX: Float, posY: Float) -> Edge {
        let centerX = posX - Float(width) / 4
        let centerY = posY - Float(height) / 4
        let cornerX = abs(centerX) - Float(width) / 4 + radius
        let cornerY = abs(centerY) - Float(height) / 4 + radius
        let arcX = max(cornerX, 0), arcY = max(cornerY, 0)
        let length = sqrt(arcX * arcX + arcY * arcY)
        let depth = max(0, radius - length - min(max(cornerX, cornerY), 0))
        guard length > 0 else { return Edge(depth: depth, facing: 0, side: 0) }
        let facing = ((centerX < 0 ? 0.51 : -0.51) * arcX + (centerY < 0 ? 0.86 : -0.86) * arcY) / length
        return Edge(depth: depth, facing: facing, side: arcX / length)
    }

    private struct Sample {
        let unitX: Float, unitY: Float, top: Float, bottom: Float
        let edge: Edge
        let fleck: Float

        func shoulder(_ angle: Float) -> Float {
            bell((unitX - 0.14 - 0.05 * angle) / 0.42) * top + bell((unitX - 0.9 - 0.05 * angle) / 0.34) * bottom
        }
    }

    private func pixel(_ point: Sample, angle: Float) -> UInt32 {
        if appearance.porcelain { return porcelain(point, angle) }
        return appearance.dark ? brushed(point, angle) : silver(point, angle)
    }

    private func porcelain(_ point: Sample, _ angle: Float) -> UInt32 {
        let unitX = point.unitX, unitY = point.unitY
        let offset = unitX - 0.23 - angle * 0.14
        let top = bell((unitY + 0.1 + offset * offset * 0.9) / 0.235)
        let side = bell((unitX - 1.06 - 0.048 * angle) / 0.195) * bell((unitY - 0.73) / 0.68)
        let studio = bell((unitX + 0.14 + 0.45 * unitY - angle * 0.08) / 0.57) * bell((unitY - 0.6) / 0.71)
        let edge = point.edge.depth < 28 ? glaze(point, angle) * rim : 0
        if appearance.dark {
            let room = 40 * top + 19 * studio + 14 * side + 10 * point.bottom * (0.18 + unitX)
            let tone = 17 + sun * room + edge
            return rgb(tone + 1.5 + 2 * point.bottom, tone + 0.35, tone + 1.9 + 5 * top - 1.3 * point.bottom)
        }
        let shade = bell((unitX - 0.93) / 0.37) * bell((unitY - 0.78) / 0.56)
        let room = 17 * top + 8 * studio + 6 * side - 3 * shade
        let tone = 235 + 5 * (1 - unitY) + 1.6 * (1 - unitX) + sun * room + edge
        return rgb(tone + 5 + 1.8 * point.bottom, tone + 3, tone - 0.4 + 5 * top + 2.5 * studio - 1.6 * point.bottom)
    }

    /// White glaze needs only a hairline reflection. A broad highlight washes out a narrow sidebar.
    private func glaze(_ point: Sample, _ angle: Float) -> Float {
        let depth = point.edge.depth, facing = point.edge.facing
        let lip = bell((depth - 2.65 - 0.75 * facing) / 1.42)
        let hot = bell((point.unitX - 0.18 - 0.11 * angle) / 0.21) * point.top
            + bell((point.unitX - 0.83 - 0.09 * angle) / 0.26) * point.bottom
        let skim = bell((depth - 1.35) / 0.52)
        let glint = bell((depth - 1.95 - 0.55 * facing) / 0.66) * max(0, 0.25 + 0.75 * facing + 0.54 * hot)
        let light = (0.28 + 0.72 * point.shoulder(angle) + 0.24 * point.edge.side) * lip
        let arc = bell((depth - 3.2 - 0.8 * facing) / 1.12) * bell((point.unitX - 0.24 - 0.13 * angle) / 0.29)
        let side = bell((depth - 2.8) / 1.37) * bell((point.unitY - 0.18 + 0.065 * angle) / 0.16)
        let base = bell((depth - 2.6) / 1.2) * bell((point.unitX - 0.79 + 0.085 * angle) / 0.31)
        let gloss = arc * point.top * 0.9 + side * point.edge.side * 0.62 + base * point.bottom * 0.62
        if appearance.dark {
            let roll = bell(depth / 9.8), broad = bell((depth - 5.2) / 4.6)
            return -11 * roll + 7 * broad + 26 * light + 12 * skim + 78 * glint + 21 * hot * lip + 43 * gloss
        }
        return 2 * light + 4 * skim + 5 * glint + 3 * gloss
    }

    private func brushed(_ point: Sample, _ angle: Float) -> UInt32 {
        let offset = point.unitY - 0.41
        let axis = point.unitX + 0.59 * point.unitY + 0.092 * angle + 0.09 * offset * offset
        let broad = bell((axis - 0.485) / 0.265), warm = bell((axis - 0.44) / 0.097), cool = bell((axis - 1.45) / 0.26)
        let glow = (24 * broad + 7 * warm) * (1.07 - 0.19 * point.unitY) + 16 * cool + 12 * point.top + 2 * point.bottom
        let fleck = point.fleck * (0.62 + 0.68 * broad + 0.22 * cool + 0.44 * bell(point.edge.depth / 5.7))
        let tone = 23 + sun * glow + bevel(point, angle, axis) + fleck
        return rgb(tone + 1.6 * broad - cool, tone + 0.9, tone + 3.1 + 3 * cool - 2.1 * broad)
    }

    private func silver(_ point: Sample, _ angle: Float) -> UInt32 {
        let axis = point.unitX - 0.245 * point.unitY + 0.064 * angle
        let band = bell((axis - 0.48) / 0.28), shade = bell((axis + 0.115) / 0.15)
        let glow = 15.5 * band - 12 * shade + 5 * point.top + 3 * point.bottom + 3 * point.unitX
        let light = sun * (glow - 7 * bell((axis - 0.83) / 0.12))
        let tone = 231 + light + point.fleck * (0.425 - 0.135 * band) + bevel(point, angle, axis)
        return rgb(tone - 2.4 + 3 * band - 1.1 * shade, tone + 0.55, tone + 4.9 - 5 * band + 1.1 * shade)
    }

    private func bevel(_ point: Sample, _ angle: Float, _ axis: Float) -> Float {
        let depth = point.edge.depth
        guard depth < 16 else { return 0 }
        let facing = point.edge.facing, shoulder = point.shoulder(angle)
        let cut = bell((depth - 1.45) / 0.78), edge = bell((depth - 0.71) / 0.42)
        let slope = bell(depth / 5.7), bevel = bell((depth - 2.3) / 1.35)
        if appearance.dark {
            let glint = 35 + 51 * shoulder + 16 * facing + 17 * sin(6 * axis - 0.35)
            return rim * (edge * glint + cut * (15 + 28 * facing + 19 * shoulder) - bevel * 13 + slope * 9)
        }
        return (35 * edge + cut * (10 + 13 * facing + 16 * shoulder) - bevel * 19 + slope * (4 + 4 * facing)) * rim
    }

    /// Repeatable noise keeps the grain stationary when changing brightness or depth.
    private func titaniumGrain() -> [Float] {
        var seed: UInt32 = 62493
        func random() -> Float {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed >> 8) / 16_777_216
        }
        var samples = [Float](repeating: 0, count: width * height)
        for row in 0..<height {
            if Task.isCancelled { return [] }
            var slow: Float = 0, fast: Float = 0
            for column in 0..<width {
                let noise = random() + random() - 1
                if appearance.dark {
                    slow = 0.974 * slow + 0.227 * noise
                    fast = 0.79 * fast + 0.613 * noise
                    samples[row * width + column] = slow * 8.2 + fast * 3.6 + noise * 4.5
                } else {
                    samples[row * width + column] = (noise + random() - 0.5) * 15.4
                }
            }
        }
        if appearance.dark {
            for _ in 0..<(samples.count / 2000) {
                let posX = Int(random() * Float(width)), posY = 1 + Int(random() * Float(height - 2))
                let span = 15 + Int(pow(random(), 1.45) * 145)
                let peak = (random() > 0.43 ? 1 : -0.87) * (7 + 20 * pow(random(), 2))
                let shoulder = 0.15 + 0.45 * random()
                for step in 0..<span {
                    let column = posX + step - span / 2
                    guard column >= 0, column < width else { continue }
                    let offset = posY * width + column
                    let streak = peak * sin(.pi * Float(step) / Float(span)) * (0.72 + 0.48 * random())
                    samples[offset] += streak
                    samples[offset + width] += streak * shoulder
                    samples[offset - width] -= streak * 0.22
                }
            }
            return samples
        }
        var matte = samples
        for offset in width..<(samples.count - width) {
            let sides = samples[offset - 1] + samples[offset + 1] + samples[offset - width] + samples[offset + width]
            let value = samples[offset] + sides * 0.16
            matte[offset] = value + 0.009 * (value * value - 63)
        }
        return matte
    }
}

private func bell(_ value: Float) -> Float { exp(-value * value) }

private func rgb(_ red: Float, _ green: Float, _ blue: Float) -> UInt32 {
    func byte(_ value: Float) -> UInt32 { UInt32(min(255, max(0, value + 0.5))) }
    return (byte(red) << 24 | byte(green) << 16 | byte(blue) << 8 | 255).bigEndian
}
