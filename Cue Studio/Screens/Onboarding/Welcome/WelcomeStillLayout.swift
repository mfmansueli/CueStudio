//
//  WelcomeStillLayout.swift
//  Cue Studio
//

import SwiftUI

/// 1.1 at the accessibility text sizes: the opening's last frame, standing still and scrolling, with the same words and art. The lit C and the
/// light behind it, "CUE STUDIO" under it, the promise and the line under it, and the three words, as Reduce Motion shows them when the story
/// is over; their type grows with the text (the scene places its words on the board's lines, which no larger text fits). "Get started" stays
/// at the bottom, in reach.
struct WelcomeStillLayout: View {
    let onStart: () -> Void

    /// How big the board is drawn, and the part of it the C takes (with room for its light): from the board's y 136 to 344.
    private static let artScale: CGFloat = 0.85
    private static let artTop: CGFloat = 136
    private static let artBottom: CGFloat = 344
    private static let time = WelcomeScript.finalTime

    var body: some View {
        VStack(spacing: 0) {
            words
            // Under the scroll, not over it: the words never show around the button.
            OnboardingPrimaryButton(title: String(localized: "Get started"), shines: true, identifier: "onboarding.getStarted", action: onStart)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
        }
    }

    private var words: some View {
        ScrollView {
            VStack(spacing: 0) {
                art
                WelcomeWordmark(time: Self.time)
                    .padding(.top, 8)
                VStack(spacing: 14) {
                    Text("A teleprompter made for your creative universe.")
                        .cueFont(34, weight: .semibold)
                        .tracking(-1.1)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("A teleprompter that follows your voice, with captions and posting to all your networks.")
                        .cueFont(16)
                        .foregroundStyle(Palette.ink2)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 28)
                FlowLayout(spacing: 8, lineSpacing: 8, alignment: .center) {
                    ForEach(Array(Self.words.enumerated()), id: \.offset) { index, word in
                        WelcomePill(
                            text: word.text, isAI: word.isAI, hit: WelcomeScript.wordHits[index], time: Self.time, space: "welcomeStill"
                        ) { _ in }
                    }
                }
                .padding(.top, 24)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("onboarding.welcomeStill")
    }

    private static var words: [(text: String, isAI: Bool)] {
        [
            (String(localized: "FOLLOWS YOUR VOICE"), false), (String(localized: "AUTO CAPTIONS"), false), (String(localized: "✦ AI SCRIPTS"), true),
        ]
    }

    /// The C lit and the violet light behind it, as the opening leaves them: the board drawn from its top, and only the C's band of it kept in
    /// the layout (the sky above it is empty by then).
    private var art: some View {
        let scale = Self.artScale
        let halo = WelcomeScript.halo.pose(at: Self.time)
        let visible = (Self.artBottom - Self.artTop) * scale
        return ZStack(alignment: .top) {
            Circle()
                .fill(RadialGradient(colors: [Palette.Universe.nightViolet.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 140))
                .frame(width: 280, height: 280)
                .scaleEffect(halo.scale * scale)
                .opacity(halo.opacity)
                // Centred on the board's (195, 240), where the opening has it.
                .offset(x: 0, y: (240 - Self.artTop) * scale - 140)
            WelcomeStarCanvas(time: Self.time, ambient: Self.time, starPath: WelcomeScript.starPath(words: []), scale: scale)
                .frame(height: Self.artBottom * scale)
                .offset(y: -Self.artTop * scale)
        }
        .frame(maxWidth: .infinity)
        .frame(height: visible, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
