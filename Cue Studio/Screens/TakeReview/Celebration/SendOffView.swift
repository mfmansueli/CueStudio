//
//  SendOffView.swift
//  Cue Studio
//

import SwiftUI

/// "On its way." (8.2), played once: the video's card folds into light, and one star per network (350 ms apart) carries it to that network's planet in
/// the universe; each planet lights and grows by one ("+1"), and a new small star lights beside YOU. The text and the buttons are there from the first
/// frame, as on the board. The scene is the board's 390 × 844 frame, scaled to the screen (`SendOffLayout`, `SendOffScript`). Under Reduce Motion it
/// simply arrives. It is the only celebration of a post (D4, owner 09/11/2026): the creator's first one says "FIRST VIDEO · FIRST STAR", and the
/// milestone icon the post opened rises in the card's place once the stars have landed (`SendOffIconRow`). At the accessibility text sizes it
/// is the story's end standing still: the universe with its new stars, then the words and the icon's row growing with the text and scrolling,
/// and the buttons at the bottom, in reach.
struct SendOffView: View {
    let video: ExportedVideo
    let networks: [ShareDestination]
    /// The year's universe with these shares in it.
    let snapshot: UniverseSnapshot
    /// The first star and the milestone icon this post tells (`FirstCelebration`).
    var moment = SendOffMoment()
    /// The milestone's icon can be used (Aurora, or Pro).
    var iconAvailable = true
    let onShareAgain: () -> Void
    let onUniverse: () -> Void
    let onDone: () -> Void
    /// "Use it" (or "Go Pro") on the icon's row.
    var onUseIcon: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sendOffFrozenAt) private var frozenAt
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Read here, inside the cover: "Use it" turns into "In use" as the icon changes, with the send-off on screen.
    @Environment(AppIconService.self) private var appIcon: AppIconService?
    @State private var start = Date.now
    /// The send-off has played: anything still moving is ambient, at 30 fps.
    @State private var isSettled = false
    /// The milestone's icon row is up (after the last landing; at once under Reduce Motion).
    @State private var showsIconRow = false

    private var counts: [Platform: Int] {
        Dictionary(uniqueKeysWithValues: Platform.allCases.map { ($0, snapshot.count(for: $0)) })
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                largeTextLayout
            } else {
                scene
            }
        }
        .task { await play() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sendoff.sheet")
        // VoiceOver's escape is Done (the milestone it told counts as told).
        .accessibilityAction(.escape, onDone)
    }

    private var scene: some View {
        GeometryReader { proxy in
            let fit = min(proxy.size.width / SendOffLayout.board.width, proxy.size.height / SendOffLayout.board.height)
            TimelineView(.animation(
                minimumInterval: isSettled ? 1.0 / 30 : nil, paused: reduceMotion || frozenAt != nil || scenePhase != .active
            )) { context in
                let time = frozenAt ?? (reduceMotion ? SendOffScript.end(networks: networks.count) + 1 : context.date.timeIntervalSince(start))
                board(time: time)
                    .frame(width: SendOffLayout.board.width, height: SendOffLayout.board.height)
                    .scaleEffect(fit)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .onChange(of: time >= SendOffScript.end(networks: networks.count)) { _, settled in isSettled = settled }
            }
            // Over the scene, outside its clock: the row animates on its own instead of being redrawn every frame.
            iconRow
                .frame(width: SendOffLayout.board.width, height: SendOffLayout.board.height, alignment: .topLeading)
                .scaleEffect(fit)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .skyBackground(wash: BgWash.sendOff)
    }

    // MARK: - Standing still (accessibility text sizes)

    /// The universe as the story leaves it (its middle band, a little smaller), the words and the icon's row under it, scrolling; the buttons
    /// one above the other at the bottom.
    private var largeTextLayout: some View {
        let scale = Self.largeTextMapScale
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    SendOffMap(networks: networks, counts: counts, time: SendOffScript.end(networks: networks.count) + 1)
                        .scaleEffect(scale)
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .frame(height: Self.largeTextMapHeight)
                        .clipped()
                        .accessibilityHidden(true)
                    if let icon = moment.icon, let milestone = moment.milestone {
                        SendOffIconRow(
                            icon: icon, milestone: milestone, isInUse: appIcon?.current == icon, isAvailable: iconAvailable, onUse: onUseIcon
                        )
                        .padding(.horizontal, 16)
                    }
                    texts(width: nil)
                }
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 10) {
                shareAgainButton
                doneButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .skyBackground(wash: BgWash.sendOff)
    }

    /// The map's middle (YOU, the orbits and the planets) drawn at this scale, in this much height.
    private static let largeTextMapScale: CGFloat = 0.9
    private static let largeTextMapHeight: CGFloat = 270

    /// Everything of the board, placed as the board places it.
    private func board(time: Double) -> some View {
        ZStack(alignment: .topLeading) {
            SendOffMap(networks: networks, counts: counts, time: time)
            card(time: time)
            texts(width: SendOffLayout.board.width - 48).offset(y: SendOffLayout.textsTop)
            VStack(spacing: 0) {
                Spacer()
                buttons.padding(.bottom, SendOffLayout.buttonsBottom)
            }
            .frame(height: SendOffLayout.board.height)
        }
    }

    // MARK: - Card

    /// The video, 54 × 96 pt under the map: it rises a little, then shrinks into the first star.
    private func card(time: Double) -> some View {
        let fold = SendOffScript.card(at: time)
        let frame = SendOffLayout.card
        let shape = RoundedRectangle(cornerRadius: SendOffLayout.cardRadius, style: .continuous)
        return TakeThumbnail(take: video.take)
            .frame(width: frame.width, height: frame.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
            .scaleEffect(fold.scale)
            .offset(y: fold.y)
            .opacity(fold.opacity)
            .position(x: frame.midX, y: frame.midY)
            .accessibilityHidden(true)
    }

    // MARK: - The milestone's icon

    /// In the card's place, under the map, once the stars have landed: it rises 10 pt and fades in (0.45 s). Its bottom stays above the
    /// words, and a bigger text grows it upwards into the empty space the card left.
    @ViewBuilder
    private var iconRow: some View {
        // Inserted with a transition, never kept under an opacity: there, "Use it"'s interactive glass took no touch (measured, 09/11/2026).
        if let icon = moment.icon, let milestone = moment.milestone, showsIconRow {
            SendOffIconRow(icon: icon, milestone: milestone, isInUse: appIcon?.current == icon, isAvailable: iconAvailable, onUse: onUseIcon)
                .padding(.horizontal, 16)
                .frame(width: SendOffLayout.board.width, height: SendOffLayout.iconRowBottom - SendOffLayout.iconRowTop, alignment: .bottom)
                .offset(y: SendOffLayout.iconRowTop)
                .transition(.opacity.combined(with: .offset(y: 10)))
        }
    }

    // MARK: - Words

    /// The headline, "On its way.", the details and the link to the universe, `width` wide (the board's) or as wide as the screen gives.
    private func texts(width: CGFloat?) -> some View {
        VStack(spacing: 8) {
            Text(moment.isFirstStar ? String(localized: "FIRST VIDEO · FIRST STAR") : headline)
                .monoFont(size: 11, weight: .semibold)
                .interfaceTracking(1.32)
                .foregroundStyle(Palette.acc)
                .accessibilityIdentifier("sendoff.headline")
            Text("On its way.")
                .cueFont(30, weight: .bold)
                .tracking(-0.6)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .cueFont(14)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
            Button(action: onUniverse) {
                HStack(spacing: 6) {
                    Text(universeLine)
                    Image(systemName: "chevron.forward").cueFont(12, weight: .bold)
                }
                .cueFont(15, weight: .semibold)
                .foregroundStyle(Palette.acc)
                .frame(minHeight: Metrics.hitTarget)
            }
            .buttonStyle(.plain)
            .padding(.top, -6)
            .accessibilityIdentifier("sendoff.universeLink")
        }
        .frame(width: width)
        .padding(.horizontal, 24)
    }

    /// "SHARED TO 3 NETWORKS", or "SHARED TO TIKTOK".
    private var headline: String {
        if networks.count == 1 { return String(localized: "SHARED TO \(networks[0].platform.label.uppercased())") }
        return String(localized: "SHARED TO \(networks.count) NETWORKS")
    }

    private var detail: String {
        var parts = [DurationText.clock(video.take.duration)]
        if video.hasCaptions { parts.append(String(localized: "captions burned in")) }
        parts.append(String(localized: "no watermark"))
        return parts.joined(separator: " · ")
    }

    /// "A new star in your 2026 universe · TikTok 13"
    private var universeLine: String {
        let year = String(snapshot.year)
        guard let first = networks.first else { return String(localized: "A new star in your \(year) universe") }
        return String(localized: "A new star in your \(year) universe · \(first.platform.label) \(snapshot.count(for: first.platform))")
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            shareAgainButton
            doneButton
        }
        .padding(.horizontal, 16)
    }

    private var shareAgainButton: some View {
        Button(action: onShareAgain) { Text("Share again") }
            .buttonStyle(.cueSecondary(.large))
            .accessibilityIdentifier("sendoff.shareAgain")
    }

    private var doneButton: some View {
        Button(action: onDone) { Text("Done") }
            .buttonStyle(.cuePrimary(.large))
            .accessibilityIdentifier("sendoff.done")
    }

    // MARK: - Haptics

    /// A `.light` tap on each arrival (the first one only when three or more land within 0.7 s), the story's one `.success` on the last
    /// landing, and a `.soft` one as the milestone's icon rises.
    private func play() async {
        let end = SendOffScript.end(networks: networks.count)
        // Standing still at the accessibility text sizes: nothing lands, so the hand feels nothing.
        guard !reduceMotion, frozenAt == nil, !dynamicTypeSize.isAccessibilitySize else {
            showsIconRow = (frozenAt ?? end) >= end
            return
        }
        start = .now
        let arrivals = SendOffScript.hapticArrivals(networks: networks.count)
        for (index, moment) in arrivals.enumerated() {
            let wait = moment - Date.now.timeIntervalSince(start)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if Task.isCancelled { return }
            if index == arrivals.count - 1 { Haptics.success() } else { Haptics.light() }
        }
        guard self.moment.icon != nil else { return }
        let wait = end - Date.now.timeIntervalSince(start)
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        if Task.isCancelled { return }
        withAnimation(.easeOut(duration: 0.45)) { showsIconRow = true }
        Haptics.soft()
    }
}
