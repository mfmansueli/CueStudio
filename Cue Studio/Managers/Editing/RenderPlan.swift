//
//  RenderPlan.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// Everything a drawing of an edit reads, worked out once from the edit and what it is drawn for (`EditRenderPurpose`): the
/// edit as drawn (for the editor's preview, its first and last clips grown to the whole recording, so a handle scrubs real
/// frames), where the edit as made starts and plays in that drawing, its transitions and zooms measured on the edit as made,
/// and the options. The composition is built from the plan alone (`EditedComposition.build(source:plan:)`), and the preview
/// keys its item on the plan (`item`), so what the player thinks it is showing and what is drawn can't drift apart.
nonisolated struct RenderPlan: Equatable, Sendable {
    /// The edit as drawn.
    let drawn: TakeEdit
    /// Where the edit as made starts in the drawing (seconds), and the pieces the growing put before its first one.
    let leadIn: TimeInterval
    let leadPieces: Int
    /// Where the edit as made plays in the drawing; music is placed on it. Nil: the whole drawing (the edit as it is).
    let window: TimeSpan?
    /// The transitions and each piece's zoom, measured on the edit as made and placed where the drawing plays them.
    let transitions: [TransitionWindow]
    let zooms: [ZoomWindow?]
    /// The phrase zooms, measured on the edit as made and placed where the drawing plays them.
    let phraseZooms: [PhraseZoomWindow]
    /// Each piece's Animation, measured as its zoom.
    let animations: [ClipAnimationWindow?]
    /// The take's sound level along the drawing (`EditedComposition.levels`): on its own track, and on the one the clips sped up
    /// or slowed down without "Keep voice pitch" play on; measured on the edit as made and placed where the drawing plays it
    /// (`soundLevels(of:leadIn:plays:)`).
    let soundLevels: [EditedComposition.Fade]
    let varispeedLevels: [EditedComposition.Fade]
    /// Where each voice-over plays (one per `drawn.voiceOvers`; nil when it isn't heard), measured on the edit as made and placed
    /// where the drawing plays it (`voiceOverSpans`).
    let voiceOvers: [TimeSpan?]
    /// The caption lines drawn, the main ones and the translation under them (`TakeEdit.shownCaptions`), timed on the edit as
    /// made and placed where the drawing plays them (`shownCaptions`); none when the captions aren't drawn.
    let captions: [CaptionCue]
    let secondCaptions: [CaptionCue]
    let options: EditedComposition.Options
    /// The frames an export draws at its morphed cuts (`MorphCutMaking`), found once the plan is made; nil in the preview.
    var morphFrames: MorphFrames?
    /// The room's sound under an export's cuts between two recordings (`RoomTonePlan`); nil in the preview.
    var roomTone: RoomToneTrack?

    init(_ edit: TakeEdit, options: EditedComposition.Options) {
        let grows = options.reachesWholeRecording
        // Punch in on cuts on the clips (`CutZoom`), so its zooms are drawn, measured and keyed like the creator's own.
        var made = edit
        if edit.cutZoom != nil { made.timeline = edit.punchedTimeline }
        var drawn = made
        if grows { drawn.timeline = made.timeline.reachable }
        self.drawn = drawn
        leadIn = grows ? made.timeline.reachableLeadIn : 0
        leadPieces = grows ? made.timeline.reachableLeadPieces : 0
        window = grows ? TimeSpan(start: leadIn, end: leadIn + made.editedDuration) : nil
        transitions = EditedComposition.transitionWindows(of: made.timeline, reachesWholeRecording: grows)
        zooms = EditedComposition.zoomWindows(of: made.timeline, reachesWholeRecording: grows)
        phraseZooms = PhraseZoomWindow.windows(of: made.phraseZooms, in: made.timeline, leadIn: leadIn)
        animations = EditedComposition.animationWindows(of: made.timeline, reachesWholeRecording: grows)
        let quiet = PauseJoin.quietJoins(in: made.timeline, suggestions: made.suggestions)
        soundLevels = Self.soundLevels(of: made.timeline, quietJoins: quiet, leadIn: leadIn) { !EditedComposition.playsVarispeed($0) }
        varispeedLevels = Self.soundLevels(of: made.timeline, quietJoins: quiet, leadIn: leadIn, plays: EditedComposition.playsVarispeed)
        voiceOvers = Self.voiceOverSpans(of: made, leadIn: leadIn, drawnDuration: grows ? drawn.editedDuration : nil)
        let shown = Self.shownCaptions(of: made, leadIn: leadIn, drawsThem: options.burnsInCaptions && made.showsCaptions)
        captions = shown.main
        secondCaptions = shown.second
        self.options = options
    }

    init(_ made: TakeEdit, purpose: EditRenderPurpose) {
        self.init(made, options: purpose.options)
    }

    /// Where each of `made`'s voice-overs plays, `leadIn` seconds into the drawing. It is measured on the edit as made, as the
    /// export measures it: one whose moment was trimmed off plays whole from where the edit starts, never from the middle of
    /// what it says. In the preview (`drawnDuration`, the drawing's length) it plays on past the end handle, where the player
    /// stops, so a handle dragged out lets it be heard on without a new item.
    static func voiceOverSpans(of made: TakeEdit, leadIn: TimeInterval, drawnDuration: TimeInterval?) -> [TimeSpan?] {
        made.voiceOvers.map { clip in
            clip.editedSpan(in: made.timeline).map { span in
                guard let drawnDuration else { return span }
                let start = leadIn + span.start
                return TimeSpan(start: start, end: min(start + clip.playedDuration, drawnDuration))
            }
        }
    }

    /// The take's sound level along `made` (`EditedComposition.levels`), placed `leadIn` seconds into the drawing: a clip's fades
    /// and a Fade's dip as the export measures and plays them, never as if the first and last clips were as long as the drawing
    /// grows them. The level the edit opens with holds from the drawing's start, so a handle scrubs at it and moving it isn't a
    /// new item.
    static func soundLevels(
        of made: EditTimeline, quietJoins: Set<Int> = [], leadIn: TimeInterval, plays: (EditSegment) -> Bool
    ) -> [EditedComposition.Fade] {
        EditedComposition.levels(for: made, quietJoins: quietJoins, plays: plays).map { fade in
            var fade = fade
            if fade.start > 0 || fade.duration > 0 { fade.start += leadIn }
            return fade
        }
    }

    /// The caption lines that show (`TakeEdit.shownCaptions`), timed on the edit as made and placed `leadIn` seconds into the
    /// drawing, words and all: a line a handle cuts through shows the words the export keeps, from where the export shows
    /// them, never the words cut off. None when they aren't drawn.
    static func shownCaptions(
        of made: TakeEdit, leadIn: TimeInterval, drawsThem: Bool
    ) -> (main: [CaptionCue], second: [CaptionCue]) {
        guard drawsThem else { return ([], []) }
        let shown = made.shownCaptions
        guard leadIn > 0 else { return shown }
        func placed(_ lines: [CaptionCue]) -> [CaptionCue] {
            lines.map { line in
                var line = line
                line.start += leadIn
                line.end += leadIn
                for index in line.words.indices {
                    line.words[index].start += leadIn
                    line.words[index].end += leadIn
                }
                return line
            }
        }
        return (placed(shown.main), placed(shown.second))
    }

    /// What makes the preview need a new item (`QuickEditPlayer`): all of the plan but where the handles are, which only moves
    /// the window the item plays, unless something drawn is measured on them.
    var item: Item { Item(self) }

    /// A preview item's identity: the drawn edit without its timeline, the pieces it plays (seamless ones as one), each clip's
    /// sound, zoom, steadiness, shape and look, the transitions, zooms and animations where they play, the voice-overs and caption
    /// lines and the take's sound levels where they play, and where the edit plays in the drawing when music is placed on it. Not the curved sound's
    /// rendering, which the player switches on its own; and not where the edit starts for a filter's grain, which counts from
    /// there: grain is noise, drawn from an earlier start it looks the same, and a handle dragged under a grainy filter would
    /// otherwise rebuild the item at every move.
    struct Item: Equatable, Sendable {
        let recipe: TakeEdit
        let spans: [TimeSpan]
        /// One per span: the recording it is of (nil: the take). Two clips of the same seconds of different recordings,
        /// swapped, are new pieces.
        let sources: [UUID?]
        /// One per span: pieces at different speeds never join.
        let speeds: [Double]
        /// One per span: a curved piece's curve (its timing is new pieces).
        let curves: [SpeedCurve?]
        let transitions: [TransitionWindow]
        let zooms: [ZoomWindow?]
        let phraseZooms: [PhraseZoomWindow]
        let animations: [ClipAnimationWindow?]
        /// Each clip's sound, zoom, steadiness and shape (its volume, mute, pitch, fades, zoom and strength, Stabilize, Rotate,
        /// Mirror and Crop).
        let pieceSettings: [[Double]]
        /// What each clip changes of the take's look (Adjust, Filters, Background).
        let clipLooks: [ClipLook?]
        /// Each clip's voice effect.
        let voiceEffects: [VoiceEffectSetting?]
        /// Where the edit plays in the drawing, when music is placed on it.
        let musicWindow: TimeSpan?
        /// The voice-overs and the caption lines where the drawing plays them. They are measured on the edit as made, so a handle
        /// that moves one (a voice-over whose moment was trimmed off, a line it cuts through) is a new item; kept to the
        /// composition's grid (1/600 s), so a handle that leaves them where they were isn't.
        private(set) var voiceOvers: [TimeSpan?]
        private(set) var captions: [CaptionCue]
        private(set) var secondCaptions: [CaptionCue]
        /// The take's sound levels where the drawing plays them, measured on the edit as made like the voice-overs: a handle that
        /// moves a clip's fade is a new item.
        private(set) var soundLevels: [EditedComposition.Fade]

        /// The item without the voice-overs, caption lines and sound levels a handle moves at every step: while a finger holds one
        /// (`QuickEditPlayer.holdsHandle`), only a change beyond them builds a new item.
        var apartFromWhatHandlesMove: Item {
            var item = self
            item.voiceOvers = []
            item.captions = []
            item.secondCaptions = []
            item.soundLevels = []
            return item
        }

        init(_ plan: RenderPlan) {
            var recipe = plan.drawn
            recipe.timeline = Self.blankTimeline
            recipe.suggestions = []
            // The cover is drawn apart from the video.
            recipe.cover = nil
            self.recipe = recipe
            let drawn = plan.drawn.timeline
            var spans: [TimeSpan] = []
            var sources: [UUID?] = []
            var speeds: [Double] = []
            var curves: [SpeedCurve?] = []
            for (index, segment) in drawn.segments.enumerated() {
                if drawn.isSeamless(index) {
                    spans[spans.count - 1].end = segment.sourceEnd
                } else {
                    spans.append(segment.span)
                    sources.append(segment.sourceID)
                    speeds.append(segment.speed)
                    curves.append(segment.speedCurve)
                }
            }
            self.spans = spans
            self.sources = sources
            self.speeds = speeds
            self.curves = curves
            transitions = plan.transitions
            zooms = plan.zooms
            phraseZooms = plan.phraseZooms
            animations = plan.animations
            pieceSettings = drawn.segments.map { segment in
                let crop = segment.orientation.crop
                return [
                    segment.volume, segment.isMuted ? 1 : 0, segment.keepsPitch ? 1 : 0, segment.soundFadeIn, segment.soundFadeOut,
                    Double(SectionZoom.allCases.firstIndex { $0 == segment.zoom } ?? -1), segment.zoomAmount,
                    Double(StabilizationLevel.allCases.firstIndex { $0 == segment.stabilization } ?? -1),
                    Double(segment.quarterTurns), segment.isMirrored ? 1 : 0,
                    crop.map { Double($0.minX) } ?? -1, crop.map { Double($0.minY) } ?? -1, crop.map { Double($0.width) } ?? -1,
                    crop.map { Double($0.height) } ?? -1,
                ]
            }
            clipLooks = drawn.segments.map(\.look)
            voiceEffects = drawn.segments.map(\.voiceEffect)
            musicWindow = plan.drawn.music.isEmpty ? nil : plan.window
            voiceOvers = plan.voiceOvers.map { span in span.map { TimeSpan(start: Self.onGrid($0.start), end: Self.onGrid($0.end)) } }
            captions = plan.captions.map(Self.lineOnGrid)
            secondCaptions = plan.secondCaptions.map(Self.lineOnGrid)
            soundLevels = (plan.soundLevels + plan.varispeedLevels).map { fade in
                var fade = fade
                fade.start = Self.onGrid(fade.start)
                fade.duration = Self.onGrid(fade.duration)
                return fade
            }
        }

        private static let blankTimeline = EditTimeline(sourceDuration: 0)

        private static func onGrid(_ time: TimeInterval) -> TimeInterval { (time * 600).rounded() / 600 }

        private static func lineOnGrid(_ line: CaptionCue) -> CaptionCue {
            var line = line
            line.start = onGrid(line.start)
            line.end = onGrid(line.end)
            for index in line.words.indices {
                line.words[index].start = onGrid(line.words[index].start)
                line.words[index].end = onGrid(line.words[index].end)
            }
            return line
        }
    }
}
