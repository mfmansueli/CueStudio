//
//  TakeReviewStackTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The review of a part works out the video's parts while it is drawn. On 18/12/2026 that ran the main thread out of stack on the iPhone 15 Pro
/// (an EXC_BAD_ACCESS in the stack guard, no recursion: the review's body, its chrome and their copies under it), after Redo this part and the
/// last take's review. The same shape here: part 1, part 2, and part 2 redone shorter, its review drawn, and the stack measured where the
/// parts are computed (`StackDepthProbe`).
@MainActor
@Suite("TakeReview stack")
struct TakeReviewStackTests {
    /// Half an iPhone's main thread (1 MB): the review of a part leaves the rest to SwiftUI and the system.
    private let budget = 512 * 1024

    @Test func aPartsReviewAfterARedoStaysWellInsideTheStack() async {
        let script = ContinuationData.script()
        let takes = [
            ContinuationData.take(1, of: script, until: "Segunda parte"),
            ContinuationData.take(2, of: script, from: "Segunda parte", until: "Terceira parte"),
            ContinuationData.take(3, of: script, from: "Segunda parte", until: "O fundo verde"),
        ]
        var options = LaunchOptions()
        options.scriptRepository = InMemoryScriptRepository(scripts: [script])
        options.takeRepository = InMemoryTakeRepository(takes: takes)
        options.draftStore = InMemoryQuickEditDraftStore()
        options.exportCounter = InMemoryExportCountStore()
        options.brandRepository = InMemoryBrandRepository()
        options.languageStore = InMemoryAppLanguageStore()
        options.platformRules = PlatformRulesService(cacheURL: nil, remoteURL: nil)
        options.referralStore = InMemoryReferralStateStore()
        options.makeReferralClient = { nil }
        options.remoteTransport = DemoRemoteTransport(connects: false)
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        options.defaults = defaults.defaults
        let services = AppServices(options: options)
        services.load()
        StackDepthProbe.reset()
        let review = TakeReviewView(
            takeID: takes[2].id, services: services, onRetake: {}, onRecordAgain: {}, onBack: {}, onSelect: { _ in }, onDeleted: { _ in },
            onRecordPart: { _ in }
        )
        let host = UIHostingController(rootView: review.environment(services))
        host.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        host.view.layoutIfNeeded()
        await Wait.until { StackDepthProbe.deepest > 0 }
        print("TakeReview stack · \(StackDepthProbe.deepest / 1024) KB under the review's parts")
        #expect(StackDepthProbe.deepest > 0, "the review never worked out its parts")
        #expect(StackDepthProbe.deepest < budget, "\(StackDepthProbe.deepest / 1024) KB of stack under the review's parts")
    }
}
