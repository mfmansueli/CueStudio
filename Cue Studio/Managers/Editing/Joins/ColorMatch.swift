//
//  ColorMatch.swift
//  Cue Studio
//

import Foundation

/// How alike two recordings' colours are where it matters (the skin, the background), and the correction that brings one to
/// the other: a gain per channel in linear light (white balance and exposure at once), fitted on patches both have. ΔE2000
/// says how different two colours look (under about 2 hardly anyone sees it; over 5 everyone does).
nonisolated enum ColorMatch {
    /// Linear sRGB, 0…1.
    struct RGB: Equatable, Sendable {
        var r: Double
        var g: Double
        var b: Double
    }

    /// CIE L*a*b* (D65).
    struct Lab: Equatable, Sendable {
        var l: Double
        var a: Double
        var b: Double
    }

    /// The most a gain changes a channel: beyond it the recordings aren't the same light and a gain would only paint them.
    static let gainRange = 0.6...1.6

    static func lab(_ color: RGB) -> Lab {
        let x = 0.4124 * color.r + 0.3576 * color.g + 0.1805 * color.b
        let y = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
        let z = 0.0193 * color.r + 0.1192 * color.g + 0.9505 * color.b
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116 }
        let fx = f(x / 0.95047), fy = f(y), fz = f(z / 1.08883)
        return Lab(l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz))
    }

    /// CIEDE2000.
    static func deltaE(_ one: Lab, _ two: Lab) -> Double {
        let c1 = hypot(one.a, one.b), c2 = hypot(two.a, two.b)
        let meanC = (c1 + c2) / 2
        let g = 0.5 * (1 - sqrt(pow(meanC, 7) / (pow(meanC, 7) + pow(25, 7))))
        let a1 = one.a * (1 + g), a2 = two.a * (1 + g)
        let c1p = hypot(a1, one.b), c2p = hypot(a2, two.b)
        func hue(_ b: Double, _ a: Double) -> Double {
            guard a != 0 || b != 0 else { return 0 }
            let angle = atan2(b, a) * 180 / .pi
            return angle >= 0 ? angle : angle + 360
        }
        let h1 = hue(one.b, a1), h2 = hue(two.b, a2)
        let dL = two.l - one.l, dC = c2p - c1p
        var dh = 0.0
        if c1p * c2p != 0 {
            dh = h2 - h1
            if dh > 180 { dh -= 360 } else if dh < -180 { dh += 360 }
        }
        let dH = 2 * sqrt(c1p * c2p) * sin(dh * .pi / 360)
        let meanL = (one.l + two.l) / 2, meanCp = (c1p + c2p) / 2
        var meanH = h1 + h2
        if c1p * c2p != 0 {
            if abs(h1 - h2) > 180 { meanH += h1 + h2 < 360 ? 360 : -360 }
            meanH /= 2
        }
        let t = 1 - 0.17 * cos((meanH - 30) * .pi / 180) + 0.24 * cos(2 * meanH * .pi / 180)
            + 0.32 * cos((3 * meanH + 6) * .pi / 180) - 0.2 * cos((4 * meanH - 63) * .pi / 180)
        let sL = 1 + 0.015 * pow(meanL - 50, 2) / sqrt(20 + pow(meanL - 50, 2))
        let sC = 1 + 0.045 * meanCp, sH = 1 + 0.015 * meanCp * t
        let rotation = -2 * sqrt(pow(meanCp, 7) / (pow(meanCp, 7) + pow(25, 7)))
            * sin(60 * exp(-pow((meanH - 275) / 25, 2)) * .pi / 180)
        return sqrt(pow(dL / sL, 2) + pow(dC / sC, 2) + pow(dH / sH, 2) + rotation * (dC / sC) * (dH / sH))
    }

    static func deltaE(_ one: RGB, _ two: RGB) -> Double { deltaE(lab(one), lab(two)) }

    /// The gain per channel that best brings `from` to `to` (least squares over the patches, each with its weight), kept
    /// inside `gainRange`.
    static func gains(from: [RGB], to: [RGB], weights: [Double]? = nil) -> RGB {
        var top = RGB(r: 0, g: 0, b: 0), bottom = RGB(r: 0, g: 0, b: 0)
        for index in 0..<min(from.count, to.count) {
            let weight = weights?[index] ?? 1
            top.r += weight * from[index].r * to[index].r; bottom.r += weight * from[index].r * from[index].r
            top.g += weight * from[index].g * to[index].g; bottom.g += weight * from[index].g * from[index].g
            top.b += weight * from[index].b * to[index].b; bottom.b += weight * from[index].b * from[index].b
        }
        func clamp(_ value: Double) -> Double { min(max(value, gainRange.lowerBound), gainRange.upperBound) }
        return RGB(
            r: bottom.r > 0 ? clamp(top.r / bottom.r) : 1, g: bottom.g > 0 ? clamp(top.g / bottom.g) : 1,
            b: bottom.b > 0 ? clamp(top.b / bottom.b) : 1
        )
    }

    static func applying(_ gains: RGB, to color: RGB) -> RGB {
        RGB(r: min(1, color.r * gains.r), g: min(1, color.g * gains.g), b: min(1, color.b * gains.b))
    }
}
