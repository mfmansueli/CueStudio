//
//  RoomTone.swift
//  Cue Studio
//

import Foundation

/// The room's own sound under a join: where a pause is cut out, the quiet that's left is filled with noise made from the
/// recording's own silence (short grains from it, laid over each other with constant-power windows, so it sounds like the room
/// and never loops audibly), and the two sides slide into it and out of it instead of cutting or dipping to digital silence.
/// Between two recordings, the tone goes from one room to the other across the gap.
nonisolated enum RoomTone {
    /// Grain length (seconds): long enough to keep the hum's pitch, short enough to never repeat a sound you'd notice.
    static let grain: TimeInterval = 0.08
    /// The crossfade into and out of the tone.
    static let fade: TimeInterval = 0.03

    /// `count` samples of room tone made from `silence` (at least two grains long), the same each time for a `seed`.
    static func make(from silence: [Float], count: Int, rate: Double, seed: UInt64 = 1) -> [Float] {
        let length = max(8, Int(grain * rate))
        guard silence.count > length, count > 0 else { return [Float](repeating: 0, count: max(0, count)) }
        var state = seed
        func random() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
        // Sine windows at half overlap: their squares add up to one, so uncorrelated grains keep the room's power.
        let window = (0..<length).map { Float(sin(Double.pi * (Double($0) + 0.5) / Double(length))) }
        let hop = length / 2
        var out = [Float](repeating: 0, count: count + length)
        var position = -hop
        while position < count {
            let from = Int(random() % UInt64(silence.count - length))
            for index in 0..<length where position + index >= 0 && position + index < out.count {
                out[position + index] += silence[from + index] * window[index]
            }
            position += hop
        }
        return Array(out.prefix(count))
    }

    /// `a` then `gap` samples of tone then `b`: `a`'s last `fade` samples slide into the tone and the tone into `b`'s first
    /// (constant power). The tone goes from `toneA` to `toneB` across the gap (the same tone within one recording).
    static func join(_ a: [Float], _ b: [Float], toneA: [Float], toneB: [Float], gap: Int, fade: Int) -> [Float] {
        let length = gap + 2 * fade
        var tone = [Float](repeating: 0, count: length)
        for index in 0..<length {
            let mix = length > 1 ? Double(index) / Double(length - 1) : 0
            let one = index < toneA.count ? toneA[index] : 0, two = index < toneB.count ? toneB[index] : 0
            tone[index] = one * Float(cos(mix * .pi / 2)) + two * Float(sin(mix * .pi / 2))
        }
        var out = Array(a.dropLast(fade))
        for index in 0..<fade {
            let mix = Double(index + 1) / Double(fade + 1)
            let side = a.count - fade + index >= 0 ? a[a.count - fade + index] : 0
            out.append(side * Float(cos(mix * .pi / 2)) + tone[index] * Float(sin(mix * .pi / 2)))
        }
        out += tone[fade..<(fade + gap)]
        for index in 0..<fade {
            let mix = Double(index + 1) / Double(fade + 1)
            let side = index < b.count ? b[index] : 0
            out.append(tone[fade + gap + index] * Float(cos(mix * .pi / 2)) + side * Float(sin(mix * .pi / 2)))
        }
        out += b.dropFirst(fade)
        return out
    }

    /// What the editor does today at a cut: `a` fades to silence over `fade` samples and `b` comes up from it.
    static func dipped(_ a: [Float], _ b: [Float], fade: Int) -> [Float] {
        var one = a, two = b
        for index in 0..<min(fade, one.count) { one[one.count - 1 - index] *= Float(index) / Float(fade) }
        for index in 0..<min(fade, two.count) { two[index] *= Float(index) / Float(fade) }
        return one + two
    }
}
