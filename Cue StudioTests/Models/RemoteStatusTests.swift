//
//  RemoteStatusTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What the teleprompter tells the remote: the take's title as the recorder says it, and what a teleprompter from before it sends.
@MainActor
@Suite("RemoteStatus")
struct RemoteStatusTests {
    @Test func carriesPartTitle() throws {
        let status = RemoteStatus(
            scriptTitle: "Morning", isPlaying: false, speed: 1, followsVoice: true, progress: 0, isRecording: false, takeNumber: 4,
            takeTitle: "Take 4"
        )
        let decoded = try JSONDecoder().decode(RemoteStatus.self, from: JSONEncoder().encode(status))
        #expect(decoded.takeTitle == "Take 4")
        // A teleprompter from before it: the number alone.
        let old = #"{"isPlaying":false,"speed":1,"followsVoice":true,"progress":0,"isRecording":false,"takeNumber":4}"#
        let older = try JSONDecoder().decode(RemoteStatus.self, from: Data(old.utf8))
        #expect(older.takeTitle == nil && older.takeNumber == 4)
    }

    @Test func theRemoteSaysWhatTheRecorderSays() async {
        let recorder = ContinuationRecorder()
        defer { recorder.tearDown() }
        let viewModel = await recorder.open()
        #expect(viewModel.remoteStatus.takeTitle == viewModel.recordingTitle)
        #expect(viewModel.recordingTitle == String(localized: "Take \(1)"))
        await viewModel.disappear()
    }
}
