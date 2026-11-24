//
//  YearInReviewView.swift
//  Cue Studio
//

import SwiftUI

/// 9.2 · Your {year} in review: a full-screen story of up to 5 slides, 3.2 s each, with 3 pt bars on top. A tap on the right half goes on, on the left
/// half goes back, the ✕ closes; the last slide has **Share my {year}**. A slide recedes as the next comes forward (`DepthTransition`). The story's
/// clock stops while the app is not active, so a call or Control Center never skips slides. Reduce Motion: the bars don't fill, nothing advances by
/// itself and the slides fade. VoiceOver: nothing advances by itself either (a slide would go while it is read); Back and Next are its two halves,
/// and each slide is read as it comes.
struct YearInReviewView: View {
    let stats: YearStats
    let isSealed: Bool
    let onShare: () -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var slideIsFocused: Bool
    @State private var index = 0
    /// Seconds of `clock` at which the slide on screen came.
    @State private var slideStart: TimeInterval = 0
    @State private var clock = MotionClock()
    /// The whole story fades in over 0.3 s (9.2 · "Year in review · open") and out over 0.2 s.
    @State private var visible = false

    /// How long a slide stays (the board's 3.2 s).
    static let slideDuration: TimeInterval = 3.2

    private var slides: [YearStats.Slide] { stats.slides }
    private var isLast: Bool { index >= slides.count - 1 }

    var body: some View {
        ZStack {
            background
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isRunning)) { context in
                let progress = advancesByItself ? min(1, max(0, (clock.elapsed(at: context.date) - slideStart) / Self.slideDuration)) : 1
                VStack(spacing: 0) {
                    YearInReviewBars(count: slides.count, index: index, progress: progress)
                        .padding(.horizontal, 12)
                        .padding(.top, 7)
                    Spacer()
                }
                .onChange(of: progress >= 1) { _, done in
                    if done, advancesByItself { advance() }
                }
            }
            if slides.indices.contains(index) {
                YearInReviewSlideView(slide: slides[index], stats: stats, isSealed: isSealed)
                    .accessibilityFocused($slideIsFocused)
                    .id(index)
                    .transition(.depth(reduceMotion: reduceMotion))
            }
            taps
            VStack {
                HStack {
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark") }
                        .buttonStyle(.cueIcon(.glass, diameter: 44))
                        .accessibilityLabel(Text("Close"))
                        .accessibilityIdentifier("yearInReview.close")
                }
                .padding(.horizontal, 16)
                .padding(.top, 19)
                Spacer()
                footer
            }
        }
        .preferredColorScheme(.dark)
        .opacity(visible ? 1 : 0)
        .presentationBackground(.clear)
        .onChange(of: isRunning, initial: true) { _, running in clock.setRunning(running, at: .now) }
        // Back or Next leaves VoiceOver where it was: it goes to the slide that came, and reads it.
        .onChange(of: index) { slideIsFocused = true }
        .onAppear {
            show()
            withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.3)) { visible = true }
        }
        .accessibilityElement(children: .contain)
        // A scene with its words placed in it: the text grows up to the first accessibility size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityIdentifier("yearInReview.screen")
        // VoiceOver's escape closes it, as ✕ does.
        .accessibilityAction(.escape, close)
    }

    // MARK: - Pieces

    private var background: some View {
        ZStack {
            Palette.Universe.nightDeep
            RadialGradient(colors: [Palette.Universe.nightViolet.opacity(0.32), .clear], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }

    /// The left half goes back and the right half goes on, under the ✕ and the button.
    private var taps: some View {
        HStack(spacing: 0) {
            // VoiceOver reaches both halves while there is a slide their way.
            Color.clear.contentShape(Rectangle()).onTapGesture { back() }
                .accessibilityLabel(Text("Back"))
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(index == 0)
                .accessibilityIdentifier("yearInReview.back")
            Color.clear.contentShape(Rectangle()).onTapGesture { advance() }
                .accessibilityLabel(Text("Next"))
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(isLast)
                .accessibilityIdentifier("yearInReview.next")
        }
        .padding(.top, 80)
        .padding(.bottom, 120)
    }

    @ViewBuilder
    private var footer: some View {
        if isLast {
            Button { onShare(); close() } label: { Text("Share my \(String(stats.year))").frame(maxWidth: .infinity) }
                .buttonStyle(.cuePrimary(.large))
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
                .accessibilityIdentifier("yearInReview.share")
        } else {
            Text("TAP TO CONTINUE")
                .monoFont(size: 10, weight: .semibold).interfaceTracking(1.5).foregroundStyle(Palette.ink2)
                .padding(.bottom, 24)
        }
    }

    /// Fades out (0.2 s) and then lets the screen go.
    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { visible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 200))
            onClose()
        }
    }

    // MARK: - Moving between slides

    private var advancesByItself: Bool { Self.advancesByItself(reduceMotion: reduceMotion, voiceOver: voiceOver) }

    /// The story moves on by itself: not with Reduce Motion, nor with VoiceOver, which reads a slide at its own pace.
    static func advancesByItself(reduceMotion: Bool, voiceOver: Bool) -> Bool { !reduceMotion && !voiceOver }

    private var isRunning: Bool { advancesByItself && scenePhase == .active }

    private func show() {
        slideStart = clock.elapsed(at: .now)
    }

    private func advance() {
        guard !isLast else { return }
        index += 1
        show()
    }

    private func back() {
        guard index > 0 else { return }
        index -= 1
        show()
    }
}
