//
//  ExportFingerprintTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("ExportFingerprint")
struct ExportFingerprintTests {
    private let take = UUID()
    private let source = URL(fileURLWithPath: "/nonexistent/take.mov")

    private func fingerprint(_ options: ExportOptions, take: UUID? = nil) -> String {
        ExportFingerprint.make(takeID: take ?? self.take, source: source, options: options)
    }

    @Test func theSameInputsGiveTheSameFingerprint() {
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        edit.timeline.trimEnd(to: 10)
        let options = ExportOptions(aspect: .portrait, edit: edit, burnsInCaptions: true, shortSide: 1080)
        #expect(fingerprint(options) == fingerprint(options))
        #expect(fingerprint(options).count == 64)
    }

    @Test func anyChangeToTheEditOrSettingsChangesIt() {
        let edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var trimmed = edit
        trimmed.timeline.trimEnd(to: 10)
        let base = ExportOptions(aspect: .portrait, edit: edit)
        let changed: [ExportOptions] = [
            ExportOptions(aspect: .portrait, edit: trimmed),
            ExportOptions(aspect: .square, edit: edit),
            ExportOptions(aspect: .portrait, edit: edit, burnsInCaptions: true),
            ExportOptions(aspect: .portrait, edit: edit, shortSide: 720),
            ExportOptions(aspect: .portrait, edit: edit, frameRate: 60),
            ExportOptions(aspect: .portrait, edit: nil),
        ]
        for options in changed {
            #expect(fingerprint(options) != fingerprint(base))
        }
        #expect(fingerprint(base, take: UUID()) != fingerprint(base))
    }

    /// Eye Contact was removed (22/10/2026): an edit saved with it on still opens, as the same edit without it, and exports
    /// like one that never had it.
    @Test func anEditSavedWithEyeContactOpensAndExportsLikeOneWithout() throws {
        let edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var saved = try #require(try JSONSerialization.jsonObject(with: JSONEncoder.library.encode(edit)) as? [String: Any])
        saved["eyeContact"] = ["engine": 2, "strength": 0.6]
        let opened = try JSONDecoder.library.decode(TakeEdit.self, from: JSONSerialization.data(withJSONObject: saved))
        #expect(opened == edit)
        let prints = [edit, opened].map { fingerprint(ExportOptions(aspect: .portrait, edit: $0, burnsInCaptions: false, shortSide: nil)) }
        #expect(prints[0] == prints[1])
    }

    @Test func aDifferentRecordingUnderTheSameNameIsADifferentExport() throws {
        let url = URL.temporaryDirectory.appending(path: "fingerprint-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let options = ExportOptions(aspect: .portrait)
        try Data([1]).write(to: url)
        let before = ExportFingerprint.make(takeID: take, source: url, options: options)
        try Data([1, 2, 3]).write(to: url)
        let after = ExportFingerprint.make(takeID: take, source: url, options: options)
        #expect(before != after)
    }

    /// Sets are written in the order they happen to be in, which Swift's hashing changes from one launch to the next: the same edit
    /// read again tomorrow is still the same video, so it costs no other free export and its file is reused.
    @Test func theSameEditIsTheSameVideoWhateverOrderItsSetsAreIn() throws {
        let layers = (0..<6).map { _ in UUID() }
        let steps = AutoEditStep.allCases
        var edit = TakeEdit(sourceDuration: 20, aspect: .portrait)
        var cover = VideoCover(source: .frame(1))
        var design = CoverDesign()
        var composition = CoverComposition(template: .educational)
        var record = AutoEditRecord()
        var again = edit
        var coverAgain = cover
        var designAgain = design
        var compositionAgain = composition
        var recordAgain = record
        // Built in one order, and in the other in a much larger table: their elements come out in different orders.
        edit.lockedLayers = Set(layers)
        record.ranSteps = Set(steps)
        record.offSteps = Set(steps.prefix(3))
        design.elements = Set(CoverElement.allCases)
        composition.title.highlights = Set(0..<6)
        var layersAgain = Set<UUID>(minimumCapacity: 512)
        layers.reversed().forEach { layersAgain.insert($0) }
        again.lockedLayers = layersAgain
        var stepsAgain = Set<AutoEditStep>(minimumCapacity: 512)
        steps.reversed().forEach { stepsAgain.insert($0) }
        recordAgain.ranSteps = stepsAgain
        var offAgain = Set<AutoEditStep>(minimumCapacity: 256)
        steps.prefix(3).reversed().forEach { offAgain.insert($0) }
        recordAgain.offSteps = offAgain
        var elementsAgain = Set<CoverElement>(minimumCapacity: 512)
        CoverElement.allCases.reversed().forEach { elementsAgain.insert($0) }
        designAgain.elements = elementsAgain
        var highlightsAgain = Set<Int>(minimumCapacity: 512)
        (0..<6).reversed().forEach { highlightsAgain.insert($0) }
        compositionAgain.title.highlights = highlightsAgain
        edit.autoEdit = record
        again.autoEdit = recordAgain
        cover.design = design
        cover.composition = composition
        coverAgain.design = designAgain
        coverAgain.composition = compositionAgain
        edit.cover = cover
        again.cover = coverAgain
        #expect(edit == again)
        // The order really differs as written (what made the same video count twice).
        let plain = JSONEncoder()
        plain.outputFormatting = [.sortedKeys]
        #expect(try plain.encode(edit) != plain.encode(again))
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: edit)) == fingerprint(ExportOptions(aspect: .portrait, edit: again)))
        // A real change still makes another video.
        again.lockedLayers.insert(UUID())
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: edit)) != fingerprint(ExportOptions(aspect: .portrait, edit: again)))
    }

    /// The other recordings of a montage and their lengths, a dictionary written as pairs in its own order.
    @Test func theOtherRecordingsOfAMontageInAnyOrderAreTheSameVideo() throws {
        let sources = (0..<6).map { (UUID().uuidString, Double($0 + 2)) }
        let base = try JSONEncoder.library.encode(TakeEdit(sourceDuration: 20, aspect: .portrait))
        func edit(_ pairs: [(String, Double)]) throws -> TakeEdit {
            var json = try #require(JSONSerialization.jsonObject(with: base) as? [String: Any])
            var timeline = try #require(json["timeline"] as? [String: Any])
            timeline["otherSources"] = pairs.flatMap { [$0.0 as Any, $0.1 as Any] }
            json["timeline"] = timeline
            return try JSONDecoder.library.decode(TakeEdit.self, from: JSONSerialization.data(withJSONObject: json))
        }
        let first = try edit(sources)
        let second = try edit(sources.reversed())
        #expect(first == second)
        #expect(ExportFingerprint.text(of: first) == ExportFingerprint.text(of: second))
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: first)) == fingerprint(ExportOptions(aspect: .portrait, edit: second)))
        let longer = try edit(sources.dropLast() + [(sources[5].0, 9)])
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: first)) != fingerprint(ExportOptions(aspect: .portrait, edit: longer)))
    }

    /// What a take never edited keeps once captions were heard for it (`TakeLibraryService.cacheCaptions`), exported without them, is the
    /// recording as it was: the same video as no edit. Burned in, shown, or with anything else changed, it is another video.
    @Test func captionsHeardForATakeNeverEditedAreNoEditUntilTheyShow() {
        var cached = TakeEdit(sourceDuration: 20, aspect: .portrait)
        cached.voiceEnhancement = .off
        cached.enhancesVoice = false
        cached.captions = [CaptionCue(text: "Okay, real talk.", start: 0, end: 1)]
        let plain = fingerprint(ExportOptions(aspect: .portrait, edit: nil))
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: cached)) == plain)
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: cached, burnsInCaptions: true)) != plain)
        var shown = cached
        shown.showsCaptions = true
        var trimmed = cached
        trimmed.timeline.trimEnd(to: 10)
        var enhanced = cached
        enhanced.voiceEnhancement = .soft
        var looked = cached
        looked.exposure = 0.2
        for edit in [shown, trimmed, enhanced, looked] {
            #expect(fingerprint(ExportOptions(aspect: .portrait, edit: edit)) != plain)
        }
    }

    /// What the editor keeps to hear captions again (the language each recording's lines were heard in, what was heard in another language
    /// and set aside) isn't in the file: an edit with it is the same video as without, so one saved before 1.0.4, which never had it, stays
    /// the video it was exported as and costs no other free export. What does change the video (a cut, a caption's words, its style, the
    /// music) still makes another one.
    @MainActor @Test func whatTheEditorKeepsToHearCaptionsAgainIsNotTheVideo() throws {
        var edit = EditFixtures.everything()
        edit.captionsHeardIn = nil
        edit.setAsideTranscripts = []
        let words = [CaptionWord(text: "Hello", start: 1, end: 1.5)]
        var heard = edit
        heard.captionsHeardIn = CaptionsHeardIn(take: CaptionTranscript(words: words, languageCode: "en"), sources: [])
        heard.setAsideTranscripts = [CaptionTranscript(words: words, languageCode: "fr")]
        let text = try #require(ExportFingerprint.text(of: edit))
        #expect(!text.contains("setAsideTranscripts") && !text.contains("captionsHeardIn"))
        #expect(ExportFingerprint.text(of: heard) == text)
        let base = fingerprint(ExportOptions(aspect: .portrait, edit: edit))
        #expect(fingerprint(ExportOptions(aspect: .portrait, edit: heard)) == base)

        var cut = heard
        cut.timeline.trimEnd(to: 5)
        var said = heard
        said.captions[0].text = "Olá"
        var styled = heard
        styled.captionStyle = styled.captionStyle == .bold ? .classic : .bold
        var music = heard
        music.music[0].length = 8
        for (name, changed) in [("cut", cut), ("words", said), ("style", styled), ("music", music)] {
            #expect(fingerprint(ExportOptions(aspect: .portrait, edit: changed)) != base, "\(name)")
        }
    }
}
