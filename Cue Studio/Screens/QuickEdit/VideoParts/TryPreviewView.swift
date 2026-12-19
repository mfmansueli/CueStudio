//
//  TryPreviewView.swift
//  Cue Studio
//

import AVFoundation
import SwiftUI

/// A part's take full screen, from its ▶︎ in Before you edit (owner, 19/12/2026: to choose a part's take knowing what each one says, not only
/// the newest): only what goes in the video for the part (`BeforeYouEditViewModel.stretch`), playing at once, on the review's player. Under it
/// the review's scrubber over that stretch alone, the part's words, where the take is among the part's ("2 of 3") with what its line in the list
/// says, **Use this** (it plays for the part, as a tap on it in the list, and the list comes back) and **Next ›** (the part's next take in the
/// list's order, the first again after the last, so two takes are compared back and forth; a swipe goes to them too, as in the review). ✕
/// goes back to the list as it was. The review's trash throws a bad take away there and then, with its Undo, only where nothing else is lost
/// with it (`BeforeYouEditViewModel.canDelete`).
struct TryPreviewView: View {
    let sheet: BeforeYouEditViewModel

    /// The take on screen: the sheet's, and the last one while the cover goes down once the sheet's is gone (what was watched, never the
    /// take it came up with).
    @State private var preview: BeforeYouEditViewModel.Preview
    @State private var playback = ReviewPlayback()
    /// Each tap that pauses blinks the pause sign once (`ReviewPauseFlash`).
    @State private var pauseFlashes = 0
    /// The panel's height at the accessibility sizes, where it scrolls when the screen can't hold it.
    @State private var largeTextPanelHeight: CGFloat?
    @SceneCaptured private var isSceneCaptured
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(sheet: BeforeYouEditViewModel, shown: BeforeYouEditViewModel.Preview) {
        self.sheet = sheet
        _preview = State(initialValue: shown)
    }

    var body: some View {
        let take = preview.take
        NavigationStack {
            ZStack {
                Palette.Takes.thumbnailWell.ignoresSafeArea()
                video(for: take)
                chrome(for: take)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar { toolbar(for: take) }
        }
        .task(id: take.id) { await run(take) }
        .onChange(of: sheet.preview) { _, now in
            guard let now else { return playback.pause() }
            let isAnother = now.take.id != preview.take.id
            preview = now
            if isAnother { announce(now) }
        }
        .background { keys }
        // "Take deleted · Undo" shows in front of the cover.
        .toastHost(inSheet: true)
        .onDisappear { playback.pause() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tryPreview.screen")
        .accessibilityAction(.magicTap) { togglePlay() }
    }

    // MARK: - Video

    private func video(for take: Take) -> some View {
        GeometryReader { proxy in
            let frame = ReviewVideoFrame.size(for: take.aspect, in: proxy.size)
            PlayerView(player: playback.player)
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        // Signed on the free plan while the screen is recorded or mirrored, as the review is (`CaptureWatermark`).
        .captureWatermarked(isSceneCaptured)
        .contentShape(Rectangle())
        .onTapGesture { togglePlay() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                guard let offset = TakeSwipe.neighbor(after: drag.translation) else { return }
                sheet.watchNeighbor(offset)
            }
        )
        // VoiceOver plays and pauses from the panel (and the magic tap): the video itself says nothing.
        .accessibilityHidden(true)
    }

    /// Play, while paused (and once the take has played its stretch): in the middle of the free space above the panel, as in the review.
    private var playButton: some View {
        ZStack {
            ReviewPauseFlash(trigger: pauseFlashes)
            if !playback.isPlaying {
                Button {
                    Haptics.light()
                    playback.play()
                } label: {
                    Image(systemName: "play.fill").offset(x: 2)
                }
                .buttonStyle(.cueIcon(.nightGlass, diameter: 64))
                .accessibilityLabel(Text("Play"))
                .accessibilityIdentifier("tryPreview.play")
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.55).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.72), value: playback.isPlaying)
    }

    /// Space, ← and → on a keyboard, as in the review.
    private var keys: some View {
        ReviewKeyCommands(
            isPlaying: playback.isPlaying, isEnabled: true, onTogglePlay: togglePlay,
            onPrevious: preview.hasOthers ? { sheet.watchNeighbor(-1) } : nil, onNext: preview.hasOthers ? { sheet.watchNeighbor(1) } : nil
        )
    }

    // MARK: - Chrome

    @ToolbarContentBuilder
    private func toolbar(for take: Take) -> some ToolbarContent {
        // The night glass on each control, as over the camera: clear glass over a bright frame read 2.4:1 (19/12/2026).
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { sheet.preview = nil }
                .buttonStyle(.glassProminent)
                .tint(Palette.Camera.controlGlass)
                .accessibilityIdentifier("tryPreview.close")
        }
        ToolbarItem(placement: .principal) {
            let line = sheet.takeLine(take, in: preview.row)
            Text(verbatim: line)
                .monoFont(.subheadline, weight: .bold)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 14)
                .frame(minHeight: Metrics.hitTarget)
                .glassEffect(.regular.tint(Palette.Camera.controlGlass), in: Capsule())
                // The bar's title keeps to the bar past the largest standard size; held at an accessibility text size, it shows large.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityAddTraits(.isHeader)
                .accessibilityShowsLargeContentViewer { Text(verbatim: line) }
                .accessibilityIdentifier("tryPreview.title")
        }
        .sharedBackgroundVisibility(.hidden)
        if sheet.canDelete(preview) {
            ToolbarItem(placement: .topBarTrailing) {
                // The review's trash: gone at once, with its Undo in the toast.
                Button {
                    playback.pause()
                    sheet.deleteWatched()
                } label: {
                    Image(systemName: "trash").foregroundStyle(Palette.ink)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.Camera.controlGlass)
                .accessibilityLabel(Text("Delete take"))
                .accessibilityInputLabels([Text("Delete"), Text("Delete take")])
                .accessibilityIdentifier("tryPreview.delete")
            }
        }
    }

    /// The free space with Play in it, and the panel under it, over the review's scrim. At the accessibility sizes the panel scrolls when it
    /// is taller than the screen leaves it; the free space keeps at least its 80 pt.
    private func chrome(for take: Take) -> some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(minHeight: 80)
                .overlay { playButton }
            VStack(spacing: 18) {
                scrubber(for: take)
                if dynamicTypeSize.isAccessibilitySize {
                    ScrollView {
                        panel
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { largeTextPanelHeight = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: largeTextPanelHeight ?? .infinity)
                } else {
                    panel
                }
            }
            .layoutPriority(1)
            .background { scrim }
        }
    }

    /// The review's playhead over the part's stretch: 0:00 is where the part starts in this take. Above what scrolls at the accessibility
    /// sizes, so a drag on it always seeks. Playing, the pause is a tap on the video, which VoiceOver doesn't reach: the playhead offers it,
    /// as the review's does.
    private func scrubber(for take: Take) -> some View {
        let span = sheet.stretch(of: take, in: preview.row)
        return ReviewScrubber(
            readProgress: { playback.progress }, duration: span.duration,
            onSeek: { playback.seek(to: $0, of: length(of: span)) }, identifier: "tryPreview.scrubber"
        )
        .accessibilityAction(named: playback.isPlaying ? Text("Pause") : Text("Play")) { togglePlay() }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    /// The part's words, where the take is among the part's with what its line says, and the two actions.
    private var panel: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: PartsWords.quoted(preview.row.opening))
                    .cueFont(.body, weight: .semibold)
                    .foregroundStyle(Palette.ink)
                    // At the accessibility sizes the panel scrolls: the words show whole.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                Text(verbatim: sheet.previewDetails(preview))
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: preview.index)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tryPreview.details")
            actions
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    /// Use this beside Next while both fit whole; otherwise one over the other, Use this first.
    @ViewBuilder
    private var actions: some View {
        if preview.hasOthers {
            ViewThatFits(in: .horizontal) {
                FairShareLayout(spacing: 10) {
                    nextButton
                    useButton
                }
                VStack(spacing: 10) {
                    useButton
                    nextButton
                }
            }
            // The row is as tall as its buttons (the layout would take all the height it is offered).
            .fixedSize(horizontal: false, vertical: true)
        } else {
            useButton
        }
    }

    private var useButton: some View {
        Button {
            playback.pause()
            sheet.useWatched()
        } label: {
            Text(verbatim: PartsWords.useThis)
        }
        .buttonStyle(.cuePrimary(.large))
        .accessibilityIdentifier("tryPreview.use")
    }

    private var nextButton: some View {
        Button { sheet.watchNeighbor(1) } label: {
            HStack(spacing: 4) {
                Text(verbatim: PartsWords.next)
                Image(systemName: "chevron.forward").imageScale(.small)
            }
        }
        .buttonStyle(CueStudioButtonStyle(variant: .glass, size: .large))
        .accessibilityLabel(Text(verbatim: PartsWords.nextTake))
        // Voice Control: what the button shows works too.
        .accessibilityInputLabels([Text(verbatim: PartsWords.next), Text(verbatim: PartsWords.nextTake)])
        .accessibilityIdentifier("tryPreview.next")
    }

    /// The panel reads over any frame: the scrim is full under it and fades out above it (the review's, `reviewPanelScrim`).
    private var scrim: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, Palette.Takes.reviewPanelScrim], startPoint: .top, endPoint: .bottom).frame(height: 56)
            Palette.Takes.reviewPanelScrim
        }
        .padding(.top, -56)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
    }

    /// The focus stays where it was (Next, the trash): VoiceOver says which take is on screen now, after what it is saying ("Take deleted, Undo").
    private func announce(_ shown: BeforeYouEditViewModel.Preview) {
        var words = AttributedString(sheet.takeLine(shown.take, in: shown.row) + ", " + sheet.previewDetails(shown))
        words.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(words).post()
    }

    // MARK: - Playing

    /// The take's stretch, from its start, playing at once: ▶︎ asked to watch it.
    private func run(_ take: Take) async {
        let span = sheet.stretch(of: take, in: preview.row)
        await playback.load(AVPlayerItem(url: sheet.videoURL(for: take)), within: span)
        guard !Task.isCancelled else { return }
        playback.play()
        await playback.follow { length(of: span) }
    }

    /// How long what plays is: the stretch, never past the recording's real end.
    private func length(of span: TimeSpan) -> TimeInterval {
        let real = playback.player.currentItem?.duration.seconds ?? .nan
        return real.isFinite ? max(0, min(span.end, real) - span.start) : span.duration
    }

    /// A tap on the video plays it, or pauses it and blinks the pause sign.
    private func togglePlay() {
        if playback.isPlaying {
            playback.pause()
            Haptics.soft()
            pauseFlashes += 1
        } else {
            Haptics.light()
            playback.play()
        }
    }
}
