//
//  LandingLight.swift
//  Cue Studio
//

import SwiftUI

/// What the creator was sent to (a reminder's video in Takes) outlined in the accent with a soft glow for a moment, so the eye finds it there:
/// the Logbook's outline for an idea that lands. It fades in and out, a change of opacity that stays with Reduce Motion. Decorative: the
/// element it outlines says what it is.
struct LandingLight<S: InsettableShape>: ViewModifier {
    let isOn: Bool
    let shape: S

    func body(content: Content) -> some View {
        content
            .overlay {
                if isOn {
                    shape.strokeBorder(Palette.acc, lineWidth: 1.5)
                        .shadow(color: Palette.acc.opacity(0.4), radius: 14)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .animation(.easeOut(duration: 0.6), value: isOn)
    }
}

extension View {
    /// Outlines the view in the accent, in `shape`, while `isOn` (`LandingLight`).
    func landingLight<S: InsettableShape>(_ isOn: Bool, in shape: S) -> some View {
        modifier(LandingLight(isOn: isOn, shape: shape))
    }
}
