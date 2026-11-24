//
//  ShareModelsTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("Sharing models")
struct ShareModelsTests {
    @Test func theShareSheetsThreeEndingsAreToldApart() {
        #expect(ActivityResult(activityType: "a", completed: true, error: nil) == .completed(activityType: "a"))
        #expect(ActivityResult(activityType: nil, completed: false, error: nil) == .cancelled)
        #expect(ActivityResult(activityType: "a", completed: false, error: CocoaError(.fileReadUnknown)) == .failed)
        // An error wins over a completed flag.
        #expect(ActivityResult(activityType: "a", completed: true, error: CocoaError(.fileReadUnknown)) == .failed)
    }

    /// Cue went to the background while the sheet was up: a sheet dismissed after that is the creator coming back from an app (Instagram's
    /// extension never finishes). A finished activity or an error still say what they are.
    @Test func aSheetLeftForAnAppIsToldFromACancelledOne() {
        #expect(ActivityResult(activityType: nil, completed: false, error: nil, leftCue: true) == .wentToAnotherApp(activityType: nil))
        let instagram = "com.burbn.instagram.shareextension"
        #expect(ActivityResult(activityType: instagram, completed: false, error: nil, leftCue: true) == .wentToAnotherApp(activityType: instagram))
        #expect(ActivityResult(activityType: "a", completed: true, error: nil, leftCue: true) == .completed(activityType: "a"))
        #expect(ActivityResult(activityType: nil, completed: false, error: CocoaError(.fileReadUnknown), leftCue: true) == .failed)
    }

    /// In a queue, coming back from an app the sheet opened is a hand-off: Cue asks "Posted on …?".
    @Test func aQueueAsksAfterAnAppTheSheetOpened() {
        #expect(ShareHandoffResult(.wentToAnotherApp(activityType: nil)) == .handedOff)
        #expect(ShareHandoffResult(.cancelled) == .cancelled)
        #expect(ShareHandoffResult(.completed(activityType: "com.apple.UIKit.activity.AirDrop")) == .elsewhere)
    }

    /// Only a finished activity, or Instagram's extension (it never finishes) taking the creator into Instagram, is a delivery: asked for as
    /// Reels, or picked in the plain share sheet ("Share to universe" › Ready to travel › the share icon).
    @Test func whatTheLedgerCountsFromASheet() {
        let wentAway = ActivityResult.wentToAnotherApp(activityType: nil)
        let instagram = "com.burbn.instagram.shareextension"
        #expect(ActivityResult.completed(activityType: "a").deliveryEvidence(to: .tiktok) == .activity(type: "a"))
        #expect(wentAway.deliveryEvidence(to: .reels) == .activity(type: nil))
        #expect(wentAway.deliveryEvidence(to: .tiktok) == nil)
        #expect(wentAway.deliveryEvidence(to: nil) == nil)
        #expect(ActivityResult.wentToAnotherApp(activityType: instagram).deliveryEvidence(to: nil) == .activity(type: instagram))
        #expect(ActivityResult.wentToAnotherApp(activityType: "com.zhiliaoapp.musically.share").deliveryEvidence(to: nil) == nil)
        #expect(ActivityResult.cancelled.deliveryEvidence(to: .reels) == nil)
    }

    @Test func onlyInstagramsExtensionStaysOpen() {
        #expect(ShareDestination.reels.keepsItsExtensionOpen)
        #expect(ShareDestination.stories.keepsItsExtensionOpen)
        #expect(!ShareDestination.tiktok.keepsItsExtensionOpen)
        #expect(!ShareDestination.linkedin.keepsItsExtensionOpen)
    }

    @Test func aDestinationRecognizesItsOwnShareExtension() {
        #expect(ShareDestination.youtube.matches(activityType: "com.google.ios.youtube.ShareExtension"))
        #expect(ShareDestination.shorts.matches(activityType: "com.google.ios.youtube.ShareExtension"))
        #expect(ShareDestination.reels.matches(activityType: "com.burbn.instagram.shareextension"))
        #expect(ShareDestination.linkedin.matches(activityType: "com.linkedin.LinkedIn.ShareExtension"))
        #expect(!ShareDestination.youtube.matches(activityType: "com.apple.UIKit.activity.AirDrop"))
        #expect(!ShareDestination.tiktok.matches(activityType: nil))
    }

    @Test func theLedgersRecordsRoundTripThroughJSON() throws {
        let operation = ExportOperation(
            id: UUID(), takeID: UUID(), fingerprint: "f", fileName: "a.mov", createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            photosAssetID: "x", countedAt: Date(timeIntervalSince1970: 1_800_000_100),
            deliveries: [.photoLibrary(assetID: "x"), .activity(type: nil), .pasteboardHandoff, .tikTokShareKit]
        )
        let data = try JSONEncoder().encode([operation])
        #expect(try JSONDecoder().decode([ExportOperation].self, from: data) == [operation])
    }

    @Test func theFileStoreKeepsOperationsBetweenLaunches() throws {
        let url = URL.temporaryDirectory.appending(path: "ledger-\(UUID().uuidString)/ExportLedger.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let operation = ExportOperation(id: UUID(), takeID: UUID(), fingerprint: "f", fileName: "a.mov", createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        FileExportLedgerStore(url: url).save([operation])
        #expect(FileExportLedgerStore(url: url).load() == [operation])
        #expect(FileExportLedgerStore(url: url.deletingLastPathComponent().appending(path: "missing.json")).load().isEmpty)
    }
}
