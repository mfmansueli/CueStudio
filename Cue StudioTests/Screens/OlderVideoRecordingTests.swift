//
//  OlderVideoRecordingTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A script with two videos (New video, then more takes): what the creator does on the older one records into the older one, never into the
/// newest (17/12/2026, M12 of the parts map).
@MainActor
@Suite("Recording into an older video")
struct OlderVideoRecordingTests {
    private let script = ContinuationData.script()
    private let newer = UUID()

    /// The older video: its first part only. The newer one: a take from the top, recorded after it.
    private var takes: [Take] {
        [
            ContinuationData.take(2, of: script, until: nil, video: newer),
            ContinuationData.take(1, of: script, until: "Segunda parte"),
        ]
    }

    private var older: UUID { TakeVideoKey.firstVideo(of: script.id, platform: script.platform) }

    @Test func takesActionsOnTheOlderCardRecordIntoIt() throws {
        let library = TakeLibraryService(repository: FakeTakeRepository(takes: takes))
        library.load()
        let presentation = PresentationService()
        let viewModel = TakesViewModel(
            takes: library, drafts: FakeDraftStore(), presentation: presentation, toast: ToastService(), now: { TestData.now }
        )
        let card = try #require(viewModel.allVideos.first { $0.takes.contains { $0.number == 1 } })
        viewModel.recordWhatsLeft(card)
        #expect(presentation.prompter?.video == older)
        #expect(presentation.prompter?.startsAtTheTop == false)
        viewModel.retake(card)
        #expect(presentation.prompter?.video == older)
        #expect(presentation.prompter?.startsAtTheTop == true)
    }

    @Test func backFromAnOlderTakesReviewGoesOnInItsVideo() async throws {
        let recorder = ContinuationRecorder(script: script, takes: takes)
        defer { recorder.tearDown() }
        let first = try #require(recorder.takes.takes.first { $0.number == 1 })
        let viewModel = await recorder.open(
            PrompterLaunch(scriptID: script.id, mode: .selfie, platform: first.platform, reviewTakeID: first.id)
        )
        #expect(viewModel.recordingVideo?.video == older)
        await viewModel.disappear()
    }

    @Test func theNewestTakesReviewKeepsTheNewestVideo() async throws {
        let recorder = ContinuationRecorder(script: script, takes: takes)
        defer { recorder.tearDown() }
        let second = try #require(recorder.takes.takes.first { $0.number == 2 })
        let viewModel = await recorder.open(
            PrompterLaunch(scriptID: script.id, mode: .selfie, platform: second.platform, reviewTakeID: second.id)
        )
        #expect(viewModel.recordingVideo?.video == newer)
        await viewModel.disappear()
    }
}
