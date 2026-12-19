//
//  DockWaveLight.swift
//  Cue Studio
//

import SwiftUI

/// One button of the dock's first row in the wave (`DockWaveService`): `step` beats after the first, it grows a little and lights, a light
/// inside it (behind its words, so they read as they always do), a rim and a halo of two rings (never a blur), and settles back
/// (`CueMotion.Duration.dockWaveStep`, peaking at `CueMotion.dockWavePeak`). How strong: `DockWaveStrength.current`. A tap on the button
/// counts as used (`DockWaveService.used`). Decorative: the button keeps its words, its touch and its accessibility.
struct DockWaveLight: ViewModifier {
    /// The lilac of the chips, or Cue's yellow for the lightbulb.
    enum Tint { case lilac, yellow }

    let button: DockWaveSchedule.Button
    let step: Int
    var tint = Tint.lilac

    @Environment(DockWaveService.self) private var wave

    /// The chips are 30 pt high in their 36 pt row: the light is drawn on the chip, not its touch area.
    nonisolated private static let chipHeight: CGFloat = 30

    func body(content: Content) -> some View {
        let strength = DockWaveStrength.current
        let colors = colors
        let hold = Double(step) * CueMotion.Duration.dockWaveStagger
        let rise = CueMotion.Duration.dockWaveStep * CueMotion.dockWavePeak
        return content
            .keyframeAnimator(initialValue: 0.0, trigger: wave.waves) { button, lift in
                // The light exists only while it shows: at rest there is nothing beside the button (its capsules, hidden or not, were
                // read as elements with no description by the accessibility audit, 18/12/2026).
                button
                    .background { if lift > 0 { Self.fill(colors.fill, strength).opacity(lift).accessibilityHidden(true) } }
                    .overlay { if lift > 0 { Self.rim(colors, strength).opacity(lift).accessibilityHidden(true) } }
                    .scaleEffect(1 + strength.grow * lift)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0, duration: max(hold, 0.001))
                    LinearKeyframe(1, duration: rise, timingCurve: CueMotion.dockWaveRise)
                    LinearKeyframe(0, duration: CueMotion.Duration.dockWaveStep - rise, timingCurve: CueMotion.dockWaveFall)
                }
            }
            .simultaneousGesture(TapGesture().onEnded { wave.used(button) })
    }

    private var colors: (fill: Color, rim: Color, halo: Color) {
        switch tint {
        case .lilac: (Palette.Scripts.waveFill, Palette.Scripts.waveRim, Palette.Scripts.waveHalo)
        case .yellow: (Palette.Scripts.waveBulbFill, Palette.Scripts.waveBulbRim, Palette.Scripts.waveBulbHalo)
        }
    }

    private nonisolated static func fill(_ color: Color, _ strength: DockWaveStrength) -> some View {
        Capsule().fill(color.opacity(strength.fill))
            .frame(height: Self.chipHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The rim on the chip's edge and, past it, the halo's rings (the inner one brighter: they overlap there, as two shadows do).
    private nonisolated static func rim(_ colors: (fill: Color, rim: Color, halo: Color), _ strength: DockWaveStrength) -> some View {
        ZStack {
            if strength.halo > 0 {
                Capsule().inset(by: -3.5).stroke(colors.halo.opacity(strength.halo * 0.3), lineWidth: 7)
                Capsule().inset(by: -1.75).stroke(colors.halo.opacity(strength.halo * 0.6), lineWidth: 3.5)
            }
            Capsule().strokeBorder(colors.rim.opacity(strength.rim), lineWidth: 1.2)
        }
        .frame(height: Self.chipHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// This button of the dock's first row in the wave, where it is among the buttons `shown` (`DockWaveLight`).
    func dockWave(_ button: DockWaveSchedule.Button, among shown: Set<DockWaveSchedule.Button>, tint: DockWaveLight.Tint = .lilac) -> some View {
        modifier(DockWaveLight(button: button, step: DockWaveSchedule.step(of: button, among: shown), tint: tint))
    }
}
