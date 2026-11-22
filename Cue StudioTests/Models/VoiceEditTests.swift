//
//  VoiceEditTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("My Cue Voice edits")
struct VoiceEditTests {
    private func service() -> (CreatorProfileService, TestDefaults) {
        let defaults = TestDefaults()
        return (CreatorProfileService(defaults: defaults.defaults), defaults)
    }

    @Test func anOptionIsToggledAndTheLimitSaysMax() {
        let (service, defaults) = service()
        defer { defaults.tearDown() }
        #expect(service.toggle("Bold claim", for: .openings) == .added)
        #expect(service.toggle("Question", for: .openings) == .added)
        #expect(service.toggle("POV", for: .openings) == .limit("Max 2 openings"))
        #expect(service.profile.openings == ["Bold claim", "Question"])
        #expect(service.toggle("Question", for: .openings) == .removed)
        #expect(service.profile.openings == ["Bold claim"])
    }

    @Test func freeTextIsCheckedBeforeItIsSaved() {
        let (service, defaults) = service()
        defer { defaults.tearDown() }
        #expect(service.addCustom("x", for: .phrases) == .rejected(.tooShort))
        #expect(service.addCustom("holy shit", for: .phrases) == .rejected(.blocked))
        #expect(service.profile.phrases.isEmpty)
        #expect(service.addCustom("Hey fam", for: .phrases) == .added)
        #expect(service.addCustom("hey FAM", for: .phrases) == .alreadyThere)
        #expect(service.profile.phrases == ["Hey fam"])
        #expect(service.profile.customTags.isEmpty, "a catchphrase lives in its own field only, so it is told once (§11, A1)")
    }

    @Test func aTypoOfAnOptionAsksFirstAndKeepMineSavesWhatWasTyped() {
        let (service, defaults) = service()
        defer { defaults.tearDown() }
        #expect(service.addCustom("Save thsi", for: .endings) == .suggest(suggestion: "Save this", original: "Save thsi"))
        #expect(service.profile.endings.isEmpty)
        #expect(service.addCustom("Save thsi", for: .endings, keepingTyped: true) == .added)
        #expect(service.profile.endings == ["Save thsi"])
    }

    @Test func formatsAndSwearingAreSavedAndCountInTheStrength() {
        let (service, defaults) = service()
        defer { defaults.tearDown() }
        let before = service.profile.voiceStrength
        #expect(service.toggle(format: .tutorial) == .added)
        // Swearing alone doesn't fill the style: it needs energy, sentences and words too.
        service.answer(.swearing, with: VoiceOption(id: Swearing.mild.rawValue, label: Swearing.mild.label))
        #expect(service.profile.voiceStrength == before + 6)
        #expect(service.toggle(format: .tutorial) == .removed)
    }

    @Test func examplesAreCappedAtThreeAndRefuseBlockedWords() {
        let (service, defaults) = service()
        defer { defaults.tearDown() }
        for index in 1...3 {
            #expect(service.addExample("Okay, real talk. This is my example number \(index). Short and mine.") == .added)
        }
        #expect(service.addExample("Okay, real talk. A fourth one that does not fit at all.") == .limit("Max 3 examples"))
        #expect(service.profile.examples.count == 3)
        service.removeExample(service.profile.examples[0].id)
        #expect(service.addExample("A shit caption that I wrote on a bad day for the page.") == .rejected(.blocked))
        #expect(service.profile.examples.count == 2)
    }
}
