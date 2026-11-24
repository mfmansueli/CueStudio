//
//  UniverseChapter.swift
//  Cue Studio
//

import SwiftUI

/// Chapter 1: "This is your universe." The creator picks what they talk about (up to three) and each topic is born as a world in orbit
/// around them ("YOU"), on one of three empty orbits that wait for it (they are the count): the chip lights, a light flies from it to its
/// orbit on a smooth curve and lands in a ring, the core pulses, the planet pops, the orbit draws and its name arrives (`TopicBirth`), the
/// hand feeling the flight and the landing. The chips come in one after another. The yellow ring that opens round the core on entry
/// carries on from the star of 1.1. The topics are the broad themes (`Niche.offered`, the owner, 03/11/2026: "Travel", not "Budget travel";
/// what inside them is said later, in My Cue Voice); where they don't all fit beside the universe, they scroll under it.
struct UniverseChapter: View {
    let onboarding: OnboardingService
    /// The opening plays (it does not in UI tests that don't ask for it, nor with Reduce Motion).
    var plays = true
    /// A second of the opening to stand still at (UI tests taking pictures); nil plays.
    var frozenAt: Double?
    /// UI tests: three topics are picked and the last one's birth stands still at this age (seconds after the pick).
    var birthFrozenAge: Double?
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isNamingTopic = false
    @State private var customName = ""
    /// What the typed topic got wrong (04 · F9, 1.2): a refused word, or a "did you mean".
    @State private var customFeedback: CustomFeedback?

    private enum CustomFeedback: Equatable {
        case message(String)
        case typo(suggestion: String, original: String)
    }
    /// When each topic was picked, to play its birth.
    @State private var born: [String: Date] = [:]
    /// The births playing now: where each light leaves from and lands, in this chapter's space.
    @State private var births: [TopicBirth] = []
    @State private var chipFrames: [String: CGRect] = [:]
    @State private var canvasFrame = CGRect.zero
    /// The universe's place on the screen, where the opening's star lands.
    @State private var canvasOnScreen = CGRect.zero
    /// The topics typed with "+ Your own", kept in the list as chips (picked or not) so they can be picked again.
    @State private var customTopics: [OnboardingTopic] = []
    /// How tall the chips are laid out: the most their scroll takes.
    @State private var chipsHeight: CGFloat = 400
    /// The chips go on under the scroll's bottom edge.
    @State private var hasMoreBelow = false
    /// The chips have scrolled up past the scroll's top edge.
    @State private var hasMoreAbove = false

    private nonisolated static let space = "universeChapter"
    private static let clip = MotionLibrary.clip("1.2_topics")
    /// The opening is over (Continue has landed at 2.5 s); the star lands on the core at 1.25 s.
    private static let openingEnd = 2.6
    private static let landing = 1.25
    /// Where the board's star lands in its 390 × 844 frame, and where it comes from: the flight is bent toward the real core.
    private static let boardCore = CGPoint(x: 195, y: 366)
    private var topicChoices: [OnboardingTopic] { Niche.offered.map(OnboardingTopic.niche) }
    /// The chips in their order: the offered topics, then the ones typed with "+ Your own".
    private var chips: [OnboardingTopic] { topicChoices + customTopics }

    /// A chip coming in: from 1.45 s, one after another (35 ms apart, closer with many chips so the last is in when the opening holds at
    /// 2.6 s), rising 12 pt out of a light blur in 0.5 s.
    private static func chipEntry(_ order: Int, of count: Int) -> PoseTrack {
        let gap = min(0.035, 0.6 / Double(max(count, 1)))
        let start = 1.45 + Double(order) * gap
        return PoseTrack(curve: .css(0.16, 1, 0.3, 1), [.init(start, opacity: 0, y: 12, blur: 3), .init(start + 0.5)])
    }

    var body: some View {
        MotionScreen(hold: Self.openingEnd, skippable: true, frozenAt: frozenAt, plays: plays) { time in
            content(time)
        }
        .onAppear { if !reduceMotion { HapticPatterns.prewarm() } }
        .task(id: plays) { await landingHaptic() }
        .task(id: birthFrozenAge) { await pickForPictures() }
    }

    /// UI tests taking pictures of a birth: two topics are already worlds and the third was just picked (its birth stands still).
    private func pickForPictures() async {
        guard birthFrozenAge != nil, onboarding.topics.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(600))
        for niche in [Niche.lifestyle, .finance, .travel] {
            let topic = OnboardingTopic.niche(niche)
            onboarding.toggle(topic)
            if let index = onboarding.topics.firstIndex(of: topic) {
                born[topic.id] = niche == .travel ? .now : .distantPast
                if niche == .travel { beginBirth(of: topic, at: index, now: .now) }
            }
        }
    }

    private func content(_ time: MotionTime) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                largeTextLayout(time)
            } else {
                standardLayout(time)
            }
        }
        .coordinateSpace(name: Self.space)
        .overlay { TopicBirthOverlay(births: births, frozenAge: birthFrozenAge) }
        .overlay { openingStar(at: time.clock) }
        .alert("Your own topic", isPresented: $isNamingTopic) {
            TextField("Budget travel", text: $customName)
            Button("Add") { addCustom() }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// The heading, the universe, the chips (scrolling under it when they don't all fit) and Continue, on one screen.
    private func standardLayout(_ time: MotionTime) -> some View {
        let clock = time.clock
        return VStack(alignment: .leading, spacing: 0) {
            heading(clock)
            // Up to 260 pt (300 on the board, made for eleven chips): the room left goes to the themes.
            universe(time, height: 96...260)
            ScrollView {
                chipList(clock)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chipsHeight = $0 }
            }
            // As tall as the chips, so the universe keeps what they leave; shorter, they scroll, and each edge fades while there is more past
            // it (the owner, 03/11/2026: the top edge cut the chips sharply), so the cut reads as "more", not as the end.
            .frame(maxHeight: chipsHeight)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(trigger: hasMoreBelow)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - 1
            } action: { _, more in
                hasMoreBelow = more
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y > geometry.contentInsets.top + 1
            } action: { _, scrolled in
                hasMoreAbove = scrolled
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: hasMoreAbove ? 36 : 0)
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: hasMoreBelow ? 36 : 0)
                }
                .animation(.easeOut(duration: 0.2), value: hasMoreAbove)
                .animation(.easeOut(duration: 0.2), value: hasMoreBelow)
            }
            Spacer(minLength: 12)
            continueButton(clock)
        }
        // The chips, the universe and the button share one screen: past the largest standard size the button left an iPhone SE.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// At the accessibility text sizes the heading, the universe and the chips scroll together, their words growing with the text, and
    /// Continue stays at the bottom, in reach.
    private func largeTextLayout(_ time: MotionTime) -> some View {
        let clock = time.clock
        return VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heading(clock)
                    universe(time, height: Self.largeTextUniverseHeight...Self.largeTextUniverseHeight)
                    chipList(clock)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            continueButton(clock)
                .padding(.top, 10)
        }
    }

    /// The universe's height at the accessibility text sizes, where it scrolls with the words.
    private static let largeTextUniverseHeight: CGFloat = 220

    private func heading(_ clock: Double) -> some View {
        OnboardingHeading(
            label: OnboardingStep.universe.chapterLabel, title: String(localized: "What do you usually talk about?"),
            // Firm (the owner, 03/11/2026): the AI's ideas and scripts come from these, so they are worth choosing well.
            subtitle: String(localized: "Choose up to 3, and choose well: the AI writes your ideas and scripts from them."),
            poses: ["L1", "L2", "L3"].map { Self.clip.pose(of: $0, at: clock) }
        )
        .padding(.horizontal, 20)
    }

    private func universe(_ time: MotionTime, height: ClosedRange<CGFloat>) -> some View {
        OnboardingUniverseCanvas(topics: onboarding.topics, born: born, opening: time, frozenBirthAge: birthFrozenAge, showsEmptyOrbits: true)
            .frame(maxWidth: .infinity)
            .frame(minHeight: height.lowerBound, maxHeight: height.upperBound)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { canvasFrame = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { canvasOnScreen = $0 }
            .motion(Self.clip.pose(of: "L4", at: time.clock))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Your universe"))
            .accessibilityValue(Text(onboarding.topics.map(\.label).joined(separator: ", ")))
    }

    /// The topics as chips, in rows about as long as each other, arriving one after another (`chipEntry`), with "+ Your own" last.
    private func chipList(_ clock: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 8, lineSpacing: -4, balanced: true) {
                ForEach(Array(chips.enumerated()), id: \.element.id) { order, topic in
                    let entry = Self.chipEntry(order, of: chips.count + 1).pose(at: clock)
                    chip(topic).opacity(entry.opacity).offset(y: entry.y).blur(radius: entry.blur)
                }
                let entry = Self.chipEntry(chips.count, of: chips.count + 1).pose(at: clock)
                yourOwnChip.opacity(entry.opacity).offset(y: entry.y).blur(radius: entry.blur)
            }
            if let customFeedback { feedbackView(customFeedback) }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func continueButton(_ clock: Double) -> some View {
        OnboardingPrimaryButton(
            title: String(localized: "Continue"), disabledTitle: String(localized: "Pick a topic"), disabledStyle: .glass,
            isEnabled: onboarding.canContinueFromTopics, shines: true, identifier: "onboarding.continue", action: onContinue
        )
        .overlay { TopicContinuePulse(since: births.last?.tap).padding(.horizontal, -1) }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .motion(Self.clip.pose(of: "L91", at: clock))
    }

    /// The star of 1.1 comes in from the top right, crosses the title and lands on the core with a soft tap of the hand (09 §14b), leaving
    /// 1.1's trail (`StarRibbon`). The board's path (its head, layer L73) ends at (195, 366); here its last stretch bends toward the core
    /// wherever this screen put it.
    private func openingStar(at clock: Double) -> some View {
        let toCore = CGPoint(x: canvasOnScreen.midX - Self.boardCore.x, y: canvasOnScreen.midY - Self.boardCore.y)
        let head: (Double) -> StarRibbon.Point = { second in
            let pose = Self.clip.pose(of: "L73", at: second)
            let weight = min(max((430 - pose.tx) / (430 - Self.boardCore.x), 0), 1)
            return (CGPoint(x: pose.tx + toCore.x * weight, y: pose.ty + toCore.y * weight), pose.opacity)
        }
        // The poses are from the screen's top left; this overlay starts where the chapter does, below the progress bar.
        return GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            StarTrail(time: clock, head: head).offset(x: -origin.x, y: -origin.y)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// The hand feels the star land on the core.
    private func landingHaptic() async {
        guard plays, frozenAt == nil, !reduceMotion else { return }
        try? await Task.sleep(for: .seconds(Self.landing))
        if !Task.isCancelled { Haptics.soft() }
    }

    private func chip(_ topic: OnboardingTopic) -> some View {
        let index = onboarding.topics.firstIndex(of: topic)
        return OnboardingTopicChip(
            title: topic.label, color: index.map(OnboardingTopic.color(at:)), tap: born[topic.id],
            isDimmed: onboarding.isFull && index == nil, identifier: "onboarding.topic.\(topic.id)"
        ) {
            pick(topic)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { chipFrames[topic.id] = $0 }
    }

    private var yourOwnChip: some View {
        Button {
            customName = ""
            customFeedback = nil
            isNamingTopic = true
        } label: {
            Text("+ Your own")
                .cueFont(12.5, weight: .semibold)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .frame(minHeight: 32)
                .overlay(Capsule().strokeBorder(Palette.ink3, style: StrokeStyle(lineWidth: 0.75, dash: [4, 3])))
                .opacity(onboarding.isFull ? 0.4 : 1)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.topic.own")
    }

    private func pick(_ topic: OnboardingTopic) {
        let wasPicked = onboarding.isPicked(topic)
        // Three are picked: another can't be, and the hand says so (a picked one is let go first).
        if onboarding.isFull, !wasPicked {
            Haptics.light()
            return
        }
        onboarding.toggle(topic)
        guard !wasPicked, let index = onboarding.topics.firstIndex(of: topic) else {
            Haptics.apply()
            return
        }
        // The hand feels the pick, the light's flight and its landing on the orbit (a tap without the flight under Reduce Motion).
        if reduceMotion { Haptics.apply() } else { HapticPatterns.playTopicFlight() }
        let now = Date.now
        born[topic.id] = now
        beginBirth(of: topic, at: index, now: now)
    }

    /// The light leaves the chip's centre and lands on the planet's orbit, where the planet will be 1.4 s from now.
    private func beginBirth(of topic: OnboardingTopic, at index: Int, now: Date) {
        guard !reduceMotion, let chip = chipFrames[topic.id], canvasFrame != .zero else { return }
        let landing = OnboardingUniverseCanvas.worldPoint(
            index: index, in: canvasFrame.size, time: now.timeIntervalSinceReferenceDate + TopicBirth.landing
        )
        let target = CGPoint(x: canvasFrame.minX + landing.x, y: canvasFrame.minY + landing.y)
        let birth = TopicBirth(
            color: OnboardingTopic.color(at: index), tap: now, from: CGPoint(x: chip.midX, y: chip.midY), to: target,
            core: CGPoint(x: canvasFrame.midX, y: canvasFrame.midY)
        )
        births = births.filter { now.timeIntervalSince($0.tap) < TopicBirth.duration } + [birth]
    }

    private func addCustom(keepingTyped: Bool = false) {
        let existing = onboarding.topics.map(\.label)
        let vocabulary = keepingTyped ? [] : topicChoices.map(\.label)
        switch VoiceTextValidator.check(customName, existing: existing, vocabulary: vocabulary) {
        case .accepted(let name):
            customFeedback = nil
            let before = Set(onboarding.topics.map(\.id))
            onboarding.addCustom(name)
            for (index, topic) in onboarding.topics.enumerated() where !before.contains(topic.id) {
                born[topic.id] = .now
                beginBirth(of: topic, at: index, now: .now)
            }
            // The topic joins the list as a chip, even if it is let go of later.
            for topic in onboarding.topics {
                if case .custom = topic, !customTopics.contains(topic) { customTopics.append(topic) }
            }
            customName = ""
        case .typo(let suggestion, let original):
            customFeedback = .typo(suggestion: suggestion, original: original)
        case .duplicate:
            customFeedback = .message(String(localized: "Already added."))
        case let other:
            customFeedback = other.message.map(CustomFeedback.message)
        }
    }

    @ViewBuilder
    private func feedbackView(_ feedback: CustomFeedback) -> some View {
        switch feedback {
        case .message(let text):
            Text(text)
                .cueFont(.footnote)
                .foregroundStyle(Palette.warnText)
                .accessibilityIdentifier("onboarding.topic.feedback")
        case .typo(let suggestion, let original):
            HStack(spacing: 10) {
                Text("Did you mean “\(suggestion)”?")
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink)
                Button("Use") {
                    customName = suggestion
                    addCustom()
                }
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.accText)
                Button("Keep mine") {
                    customName = original
                    addCustom(keepingTyped: true)
                }
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.ink2)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("onboarding.topic.feedback")
        }
    }
}
