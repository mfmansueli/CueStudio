//
//  RecognizersAtOnceDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Cue_Studio

/// How many speech recognizers this device runs for one app at once, and whether a take is captioned with another one still listening.
/// On an iPhone 15 Pro (iOS 27.2) Voice Following, left listening behind the review, plus the two captions use were one too many:
/// "Maximum number of recognizers reached", and a new creator's first video had no captions in any language (16/12/2026).
/// Opt-in (`TEST_RUNNER_CUE_SPEECH_E2E=1`).
@Suite(
    "Recognizers at once on this device",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_SPEECH_E2E"] != nil)
)
@MainActor
struct RecognizersAtOnceDeviceTests {
    private func listening(_ count: Int) async -> (open: [SpeechRecognitionManager], failure: String?) {
        var open: [SpeechRecognitionManager] = []
        for _ in 0..<count {
            let manager = SpeechRecognitionManager()
            let result = await manager.start(script: "An idea is good.", language: .language(.english)) { _ in }
            guard case .listening = result else { return (open, "\(result)") }
            open.append(manager)
        }
        return (open, nil)
    }

    @Test func howManyListenAtOnce() async throws {
        KeepScreenAwake.enable()
        let (open, failure) = await listening(6)
        print("RECOGNIZERS at once: \(open.count) · then \(failure ?? "no limit in six")")
        open.forEach { $0.stop() }
        #expect(!open.isEmpty)
    }

    /// With none, one or two others listening, a take still gets its captions: with both places taken it waits for one (here they are
    /// let go after two seconds).
    @Test func aTakeIsCaptionedWhileAnotherListens() async throws {
        KeepScreenAwake.enable()
        for others in 0...2 {
            let (open, failure) = await listening(others)
            if others == 2 {
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    open.forEach { $0.stop() }
                }
            }
            let service = TakeEditService(sounds: RecordingSoundCache(), myWords: FakeMyWordsStore())
            do {
                let outcome = try await service.captions(
                    forVideoAt: TestBundle.url("speech-en-US", "m4a"), script: "", language: .language(.english), spokenAmong: [], progress: { _ in }
                )
                guard case .captions(let lines, _) = outcome else {
                    Issue.record("\(others) others: \(outcome)")
                    continue
                }
                print("RECOGNIZERS \(open.count) others listening (\(failure ?? "all started")): \(lines.count) lines")
            } catch {
                print("RECOGNIZERS \(open.count) others listening: FAILED \(error)")
                Issue.record("\(others) others: \(error)")
            }
            open.forEach { $0.stop() }
            try await Task.sleep(for: .seconds(1))
        }
    }
}
