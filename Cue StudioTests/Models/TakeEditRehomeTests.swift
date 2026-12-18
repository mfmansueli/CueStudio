//
//  TakeEditRehomeTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// An edit kept on another take of its video (the take holding it was deleted): every piece and everything pinned to a recording stays on the
/// recording it was on.
@Suite("TakeEdit rehomed")
struct TakeEditRehomeTests {
    private let second = ClipSource(fileName: "second.mov", duration: 20, title: "Second part")
    private let third = ClipSource(fileName: "third.mov", duration: 15, title: "Third part")
    private let former = ClipSource(fileName: "first.mov", duration: 30, title: "First part")

    /// The first part (the take), then the second and the third, with something on each.
    private func montage() -> TakeEdit {
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        edit.timeline.trimEnd(to: 10)
        edit.timeline.insertClip(source: second.id, duration: second.duration)
        edit.timeline.insertClip(source: third.id, duration: third.duration)
        edit.sources = [second, third]
        var heard = CaptionCue(text: "Second", start: 1, end: 2)
        heard.sourceID = second.id
        edit.captions = [CaptionCue(text: "First", start: 1, end: 2), heard]
        edit.phraseZooms = [PhraseZoom(span: TimeSpan(start: 2, end: 3))]
        edit.blurRegions = [BlurRegion(target: .recording(nil), span: TimeSpan(start: 0, end: 5), box: NormalizedBox(x: 0, y: 0, width: 0.2, height: 0.2))]
        edit.cover = VideoCover(source: .frame(5))
        edit.voiceReach = .takeOnly
        edit.cleanUpAnalyzed = true
        return edit
    }

    @Test func eachRecordingKeepsItsPieces() {
        let edit = montage()
        let moved = edit.rehomed(heir: second.id, heirDuration: second.duration, formerTake: former)
        #expect(moved.timeline.segments.map(\.sourceID) == [former.id, nil, third.id])
        #expect(moved.sourceDuration == 20)
        #expect(moved.timeline.duration(ofSource: former.id) == 30)
        #expect(moved.timeline.editedDuration == edit.timeline.editedDuration)
        #expect(moved.sources.map(\.id) == [third.id, former.id])
        #expect(moved.captions.map(\.sourceID) == [former.id, nil])
        #expect(moved.phraseZooms.map(\.sourceID) == [former.id])
        #expect(moved.blurRegions.map(\.target.recordingID) == [former.id])
        #expect(moved.cover?.source.frame?.sourceID == former.id && moved.cover?.source.frame?.time == 5)
        #expect(moved.voiceReach == .allRecordings(except: [third.id]), "the take was the only one treated: it still is, and the heir")
        #expect(moved.cleanUpAnalyzedSources == [former.id] && !moved.cleanUpAnalyzed)
    }

    /// The languages the lines were heard in, and what was heard in another, stay with their recordings.
    @Test func whatWasHeardStaysWithItsRecording() {
        var edit = montage()
        var setAside = CaptionTranscript(words: [], languageCode: "es")
        setAside.sourceID = second.id
        edit.setAsideTranscripts = [setAside, CaptionTranscript(words: [], languageCode: "fr")]
        var heard = CaptionsHeardIn(take: nil, sources: [])
        heard.take = "pt"
        heard.sources = [second.id.uuidString: "en", third.id.uuidString: "ja"]
        edit.captionsHeardIn = heard
        let moved = edit.rehomed(heir: second.id, heirDuration: second.duration, formerTake: former)
        #expect(moved.setAsideTranscripts.map(\.sourceID) == [nil, former.id])
        #expect(moved.captionsHeardIn?.take == "en")
        #expect(moved.captionsHeardIn?.sources == [former.id.uuidString: "pt", third.id.uuidString: "ja"])
    }

    /// An edit of one take alone (not a montage): its texts are pinned to its pieces first, then play on the deleted take's recording.
    @Test func anEditOfOneTakeIsPinnedBeforeItMoves() {
        var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
        edit.texts = [TextOverlay(role: .title, style: .bold, span: TimeSpan(start: 2, end: 4))]
        let moved = edit.rehomed(heir: nil, heirDuration: 12, formerTake: former)
        #expect(moved.timeline.isArranged)
        #expect(moved.timeline.segments.map(\.sourceID) == [former.id])
        #expect(moved.timeline.editedDuration == 30)
        #expect(moved.texts.first?.clipAnchor?.sourceID == former.id)
        #expect(moved.sourceDuration == 12)
    }

    /// What `rehomed` walks: a field added to `TakeEdit` fails here until someone looks at whether it names a recording (and moves it in
    /// `TakeEdit+Rehome.swift`), so a moved edit never plays the wrong recording.
    @Test func everyFieldWasLookedAt() {
        let fields = Mirror(reflecting: TakeEdit(sourceDuration: 1, aspect: .portrait)).children.compactMap(\.label)
        let known: Set<String> = [
            "timeline", "sources", "suggestions", "cleanUpAnalyzed", "cleanUpAnalyzedSources", "pauseHearings", "pauseThreshold", "pauseGap",
            "cleanUpHearing", "volume", "enhancesVoice", "reducesNoise", "audioVersion", "voiceEnhancement", "noiseReduction", "voiceReach",
            "evensOutVoices", "music", "newMusic", "snapsToBeats", "lockedLayers", "backgrounds", "exposure", "contrast", "warmth", "saturation",
            "highlights", "shadows", "sharpness", "vibrance", "tint", "skin", "autoCorrection", "autoAmount", "filter", "filterAmount",
            "lookVersion", "aspect", "cropOffset", "cropFit", "faceFollow", "safeGuide", "showsCaptions", "suggestsEmphasis", "phraseZooms",
            "autoEdit", "cutZoom", "phraseZoomStrength", "captionCollection", "captionStyle", "captionLook", "captionPreset", "captionPosition",
            "captionAnimation", "captionTranslations", "captionDisplay", "captions", "captionTranscript", "sourceTranscripts", "captionLanguage",
            "texts", "media", "splitScreen", "blurRegions", "blurLook", "brandKit", "voiceOvers", "creatorStyle", "textLook", "textPreset", "cover",
            "copiedLook", "pasteLookChoice",
            // Takes the editor offered, by id: a moved edit keeps them (none is a recording it plays).
            "partsSeen",
            // Heard per recording: moved with it (`moveRecordings`).
            "captionsHeardIn", "setAsideTranscripts",
        ]
        #expect(Set(fields).subtracting(known).isEmpty, "new fields: \(Set(fields).subtracting(known).sorted())")
    }
}
