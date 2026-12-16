//
//  VoiceTextValidatorTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("My Cue Voice validation (04 · F9)")
struct VoiceTextValidatorTests {
    private let endings = ["Save this", "Follow for more", "Comment your answer", "Link in bio"]

    @Test func twoToFortyCharactersAreAccepted() {
        #expect(VoiceTextValidator.check("Hi") == .accepted("Hi"))
        #expect(VoiceTextValidator.check("  Hey fam  ") == .accepted("Hey fam"))
        #expect(VoiceTextValidator.check("a") == .tooShort)
        #expect(VoiceTextValidator.check("") == .tooShort)
        #expect(VoiceTextValidator.check(String(repeating: "x", count: 41)) == .tooLong(limit: 40))
        #expect(VoiceTextValidator.check(String(repeating: "x", count: 40)) == .accepted(String(repeating: "x", count: 40)))
    }

    /// What a creator wrote under "How you usually end" on 16/12/2026 and couldn't keep: a call to action with what it offers is a sentence.
    @Test func aSentenceOfTheirsHasRoomForAWholeCallToAction() {
        let ending = "Clique no link da Bio e teste 14 dias grátis"
        #expect(VoiceTextValidator.check(ending) == .tooLong(limit: 40))
        #expect(VoiceTextValidator.check(ending, lengths: VoiceTextValidator.sentenceLengths) == .accepted(ending))
        let long = String(repeating: "x", count: 121)
        #expect(VoiceTextValidator.check(long, lengths: VoiceTextValidator.sentenceLengths) == .tooLong(limit: 120))
        #expect(VoiceTextCheck.tooLong(limit: 40).message == "Keep it under 40 characters.")
        #expect(VoiceTextCheck.tooLong(limit: 120).message == "Keep it under 120 characters.")
        for item in [VoicePersonalityItem.endings, .openings, .phrases] { #expect(item.lengths == VoiceTextValidator.sentenceLengths) }
        #expect(VoicePersonalityItem.formats.lengths == VoiceTextValidator.lengths)
    }

    @Test func aBlockedWordIsRefusedInAnyLanguageAndAnyCase() {
        #expect(VoiceTextValidator.check("what the FUCK") == .blocked)
        #expect(VoiceTextValidator.check("que merda") == .blocked)
        #expect(VoiceTextValidator.check("putain de jour") == .blocked)
        #expect(VoiceTextValidator.check("kill yourself") == .blocked)
        #expect(VoiceTextValidator.check("scheisse") == .blocked)
    }

    @Test func harmlessWordsThatContainAStemAreNotBlocked() {
        for word in ["Hello there", "computador novo", "Scunthorpe", "reputation matters", "shell script", "class act"] {
            #expect(!VoiceTextValidator.isBlocked(word), Comment(rawValue: word))
        }
    }

    @Test func aRepeatIsDetectedIgnoringCaseAndAccents() {
        #expect(VoiceTextValidator.check("SAVE THIS", existing: endings) == .duplicate(existing: "Save this"))
        #expect(VoiceTextValidator.check("  save this ", existing: endings) == .duplicate(existing: "Save this"))
        #expect(VoiceTextValidator.check("Café", existing: ["cafe"]) == .duplicate(existing: "cafe"))
    }

    @Test func aSmallTypoOfAnOptionOffersTheOption() {
        #expect(VoiceTextValidator.check("Save thsi", vocabulary: endings) == .typo(suggestion: "Save this", original: "Save thsi"))
        #expect(VoiceTextValidator.check("Follow for mroe", vocabulary: endings) == .typo(suggestion: "Follow for more", original: "Follow for mroe"))
        // An exact option, or something that is not close to any, is accepted as typed.
        #expect(VoiceTextValidator.check("Save this", vocabulary: endings) == .accepted("Save this"))
        #expect(VoiceTextValidator.check("See you Sunday", vocabulary: endings) == .accepted("See you Sunday"))
    }

    @Test func messagesAreTheOnesTheFlowPromises() {
        #expect(VoiceTextCheck.blocked.message == "Apple Intelligence can’t use this word.")
        #expect(VoiceTextCheck.duplicate(existing: "x").message == "Already added.")
        #expect(VoiceTextCheck.typo(suggestion: "Save this", original: "x").message == "Did you mean “Save this”?")
        #expect(VoiceTextCheck.accepted("x").message == nil)
    }

    @Test func anExampleNeedsAFewSentencesAndNoBlockedWords() {
        #expect(VoiceTextValidator.checkExample("Too short.") == .tooShort)
        #expect(VoiceTextValidator.checkExample("Okay, real talk. I used to hit snooze four times. Then I tried this.") != .tooShort)
        #expect(VoiceTextValidator.checkExample("This is some fucking long caption I wrote last week for my page.") == .blocked)
    }
}
