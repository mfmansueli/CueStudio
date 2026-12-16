//
//  TranslationTaskRunTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
import Translation
@testable import Cue_Studio

/// The system's translation task runs only for a configuration unlike the last one it ran, even with none in between: each request has to
/// give another, also the same languages asked for again (a creator's captions stayed on "Translating on your iPhone…" for good,
/// 16/12/2026). What the task really does is checked on an iPhone (`CaptionTranslationDeviceUITests`).
@MainActor
@Suite("TranslationTaskRun")
struct TranslationTaskRunTests {
    private let english = Locale.Language(identifier: "en")

    private func request(_ target: CueLanguage, from source: Locale.Language? = nil) -> TranslationRequest {
        TranslationRequest(source: source ?? english, target: target, replacingRevised: false)
    }

    /// As the editor asks: the request goes away when a translation ends or is stopped, and the next one comes after that.
    @Test func theSameLanguagesAskedForAgainAreNeverTheOnesThatRan() throws {
        var run = TranslationTaskRun()
        var ran: [TranslationSession.Configuration] = []
        for target in [CueLanguage.spanish, .spanish, .japanese, .spanish, .japanese, .japanese] {
            run.ask(for: request(target))
            let configuration = try #require(run.configuration)
            #expect(!ran.contains(configuration))
            #expect(configuration.source == english && configuration.target == target.locale.language)
            ran.append(configuration)
            run.ask(for: nil)
            #expect(run.configuration == nil, "nothing is left running")
        }
    }

    @Test func anotherSourceIsAnotherPair() throws {
        var run = TranslationTaskRun()
        run.ask(for: request(.japanese))
        run.ask(for: request(.japanese, from: Locale.Language(identifier: "de")))
        #expect(run.configuration?.source == Locale.Language(identifier: "de"))
    }
}
