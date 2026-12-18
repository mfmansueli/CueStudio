//
//  ScriptLanguageModelTests.swift
//  Cue StudioTests
//

import Foundation
import Speech
import Synchronization
import Testing
@testable import Cue_Studio

/// Whatever goes wrong while the script's model is prepared, the recognizer opens without it, and never waits past the timeout.
@Suite("ScriptLanguageModel")
struct ScriptLanguageModelTests {
    private let script = "Sabahlarımı değiştiren üç alışkanlık var."
    private let locale = Locale(identifier: "tr-TR")
    private let ready = SFSpeechLanguageModel.Configuration(languageModel: URL(filePath: "/tmp/cue-test.lm"))

    private struct Failed: Error {}

    @Test func aPreparedModelIsUsed() async {
        let ready = ready
        let model = ScriptLanguageModel(prepare: { _, _, _ in ready })
        #expect(await model.configuration(for: script, locale: locale) == ready)
    }

    @Test func aFailedPreparationOpensWithoutTheModel() async {
        let model = ScriptLanguageModel(prepare: { _, _, _ in throw Failed() })
        #expect(await model.configuration(for: script, locale: locale) == nil)
    }

    @Test func aSlowPreparationOpensWithoutTheModelAtTheTimeout() async {
        let ready = ready
        let model = ScriptLanguageModel(timeout: .milliseconds(200), prepare: { _, _, _ in
            try await Task.sleep(for: .seconds(20))
            return ready
        })
        let began = ContinuousClock.now
        #expect(await model.configuration(for: script, locale: locale) == nil)
        #expect(began.duration(to: .now) < .seconds(10))
    }

    @Test func aScriptWithNothingToLearnIsNotPrepared() async {
        let asked = Mutex(false)
        let ready = ready
        let model = ScriptLanguageModel(prepare: { _, _, _ in
            asked.withLock { $0 = true }
            return ready
        })
        #expect(await model.configuration(for: " … ", locale: locale) == nil)
        #expect(!asked.withLock { $0 })
    }

    @Test func theSameScriptHasTheSameNameOnEveryLaunch() {
        #expect(ScriptLanguageModel.key(of: script) == ScriptLanguageModel.key(of: script))
        #expect(ScriptLanguageModel.key(of: script) != ScriptLanguageModel.key(of: script + " "))
        #expect(ScriptLanguageModel.key(of: "") == "cbf29ce484222325")
    }

    @Test func offUnlessAskedFor() {
        #expect(ScriptLanguageModel.isEnabled == (ProcessInfo.processInfo.environment["CUE_SCRIPT_LANGUAGE_MODEL"] == "1"))
    }
}
