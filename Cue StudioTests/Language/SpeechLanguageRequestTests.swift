//
//  SpeechLanguageRequestTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("SpeechLanguageRequest")
struct SpeechLanguageRequestTests {
    @Test func theVoiceFollowingLanguageWins() {
        let request = SpeechLanguageRequest(voiceFollowing: .english, scriptLanguage: .portugueseBrazil, scriptText: "Oi", systemLanguages: [])
        #expect(request == .language(.english))
    }

    @Test func sameAsScriptUsesTheScriptsLanguage() {
        let request = SpeechLanguageRequest(voiceFollowing: nil, scriptLanguage: .portugueseBrazil, scriptText: "Hello", systemLanguages: [])
        #expect(request == .language(.portugueseBrazil))
    }

    @Test func aScriptOnAutoDetectIsReadFromItsText() {
        let request = SpeechLanguageRequest(voiceFollowing: nil, scriptLanguage: nil, scriptText: "Olá", systemLanguages: ["pt-PT"])
        #expect(request == .detect(text: "Olá", systemLanguages: ["pt-PT"]))
    }

    /// A take found to be spoken in the creator's own variant, on Auto, is heard as Auto hears it: the variant first, Cue's default
    /// for the language after it. A language picked, and a language Auto found, are heard in it alone, as before.
    @Test func aVariantFoundOnAutoIsHeardAsAutoHearsIt() {
        let auto = SpeechLanguageRequest.detect(text: "", systemLanguages: ["pt-PT", "en-GB"])
        #expect(auto.hearing(.portuguesePortugal) == .detect(text: "", systemLanguages: ["pt-PT"]))
        #expect(SpeechLocaleResolver.target(for: auto.hearing(.portuguesePortugal))?.candidates.map { $0.identifier(.bcp47) } == ["pt-PT", "pt-BR", "pt"])
        #expect(auto.hearing(.englishUK) == .detect(text: "", systemLanguages: ["en-GB"]))
        #expect(auto.hearing(.portugueseBrazil) == .language(.portugueseBrazil))
        #expect(auto.hearing(.english) == .language(.english))
        let picked = SpeechLanguageRequest.language(.english)
        #expect(picked.hearing(.portuguesePortugal) == .language(.portuguesePortugal))
        #expect(picked.hearing(.spanish) == .language(.spanish))
    }
}
