//
//  TakeFinishTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// How a finished video went out (6.2): shared, or only saved, where, and when; never "saved" without proof.
@Suite("TakeFinish")
struct TakeFinishTests {
    private let now = TestData.now
    private let hour: TimeInterval = 3600

    private func take(exported: Bool = true, number: Int = 1) -> Take {
        var take = TestData.take(scriptID: UUID(), number: number, recordedAt: now)
        take.isExported = exported
        return take
    }

    private func operation(
        of take: Take, _ deliveries: [DeliveryEvidence], countedAt: Date? = nil, createdAt: Date? = nil, isCounted: Bool = true
    ) -> ExportOperation {
        let counted = isCounted ? countedAt ?? now : nil
        return ExportOperation(
            id: UUID(), takeID: take.id, fingerprint: "f", fileName: "Cue.mov", createdAt: createdAt ?? counted ?? now, countedAt: counted,
            deliveries: deliveries
        )
    }

    private func finish(
        _ takes: [Take], _ operations: [ExportOperation] = [], records: [ShareRecord] = [], isLedgerRead: Bool = true
    ) -> TakeFinish? {
        TakeFinish(takes: takes, facts: TakeFinishFacts(operations: operations, records: records, isLedgerRead: isLedgerRead))
    }

    @Test(arguments: [
        (DeliveryEvidence.photoLibrary(assetID: "a"), TakeFinish.Kind.saved),
        (.photoLibrary(assetID: nil), .saved),
        (.activity(type: "com.apple.UIKit.activity.AirDrop"), .saved),
        (.activity(type: "com.apple.UIKit.activity.SaveToCameraRoll"), .saved),
        (.activity(type: "com.apple.DocumentManagerUICore.SaveToFiles"), .saved),
        // Sent to someone, as WhatsApp is.
        (.activity(type: "com.apple.UIKit.activity.Message"), .shared),
        (.activity(type: "com.apple.UIKit.activity.Mail"), .shared),
        (.activity(type: "com.apple.UIKit.activity.PostToFacebook"), .shared),
        (.activity(type: "com.apple.UIKit.activity.PostToTwitter"), .shared),
        (.activity(type: "com.zhiliaoapp.musically.ShareExtension"), .shared),
        (.activity(type: "net.whatsapp.WhatsApp.ShareExtension"), .shared),
        // No name: Instagram opened from its extension, or an activity iOS doesn't name.
        (.activity(type: nil), .shared),
        (.pasteboardHandoff, .shared),
        (.tikTokShareKit, .shared),
    ])
    func eachDeliverySaysSavedOrShared(_ evidence: DeliveryEvidence, _ kind: TakeFinish.Kind) {
        let take = take()
        #expect(finish([take], [operation(of: take, [evidence])])?.kind == kind)
    }

    @Test func savedAndThenHandedToANetworkIsShared() {
        let take = take()
        #expect(finish([take], [operation(of: take, [.photoLibrary(assetID: "a"), .tikTokShareKit])])?.kind == .shared)
        // Another edit of it, saved later, doesn't take the share back.
        let shared = operation(of: take, [.activity(type: "com.linkedin.LinkedIn.ShareExtension")]), saved = operation(of: take, [.photoLibrary(assetID: "b")])
        #expect(finish([take], [shared, saved])?.kind == .shared)
    }

    /// Saved with the network's app opened: shared only once the creator says it is live.
    @Test func savedIsSharedOnceThePostIsConfirmed() {
        let take = take()
        let saved = operation(of: take, [.photoLibrary(assetID: "a")])
        #expect(finish([take], [saved])?.kind == .saved)
        let confirmed = finish([take], [saved], records: [ShareRecord(takeID: take.id, date: now, platforms: [.tiktok, .shorts], topic: nil)])
        #expect(confirmed?.kind == .shared)
        #expect(confirmed?.networks == [.tiktok, .shorts])
    }

    /// A post confirmed before its networks were kept says no network: the one it was recorded for would be a guess.
    @Test func aConfirmedPostWithNoNetworkNamesNone() {
        let take = take()
        let finish = finish([take], records: [ShareRecord(takeID: take.id, date: nil, topic: nil)])
        #expect(finish?.kind == .shared)
        #expect(finish?.networks.isEmpty == true && finish?.date == nil)
    }

    @Test func whatCantBeProvedStaysShared() {
        let take = take()
        let photos = DeliveryEvidence.photoLibrary(assetID: "a")
        #expect(finish([take])?.kind == .shared, "exported before the ledger existed")
        #expect(finish([take], [operation(of: take, [])])?.kind == .shared, "counted with no delivery of its own")
        #expect(finish([take], [operation(of: take, [photos], isCounted: false)])?.kind == .shared)
        #expect(finish([take], [operation(of: take, [photos])], isLedgerRead: false)?.kind == .shared, "the ledger couldn't be read")
        // Its oldest deliveries went: one of them may have been the network.
        let full = (0..<ExportOperation.maxDeliveriesKept).map { DeliveryEvidence.photoLibrary(assetID: "\($0)") }
        #expect(finish([take], [operation(of: take, full)])?.kind == .shared)
        #expect(finish([take], [operation(of: take, Array(full.dropLast()))])?.kind == .saved)
    }

    /// The same video made again for the queue carries the count with no delivery: the save that counted is still the proof.
    @Test func aFileThatOnlyInheritedItsCountChangesNothing() {
        let take = take()
        #expect(finish([take], [operation(of: take, [.photoLibrary(assetID: "a")]), operation(of: take, [])])?.kind == .saved)
    }

    @Test func anyTakeOfTheVideoMayHoldTheShare() {
        let first = take(), second = take(number: 2), untouched = take(exported: false, number: 3)
        let saved = operation(of: first, [.photoLibrary(assetID: "a")])
        #expect(finish([first, untouched], [saved])?.kind == .saved, "a take that never went out proves nothing against it")
        #expect(finish([first, second], [saved])?.kind == .shared, "the second went out with no record of how")
        #expect(finish([first, second], [saved, operation(of: second, [.tikTokShareKit])])?.kind == .shared)
        #expect(finish([first, second], [saved, operation(of: second, [.photoLibrary(assetID: "b")])])?.kind == .saved)
        let record = ShareRecord(takeID: untouched.id, date: now, platforms: [.reels], topic: nil)
        #expect(finish([first, untouched], [saved], records: [record])?.networks == [.reels])
    }

    @Test func aVideoThatNeverWentOutHasNone() {
        let take = take(exported: false)
        #expect(finish([take]) == nil)
        #expect(finish([take], [operation(of: take, [], isCounted: false)]) == nil)
    }

    @Test func theDateIsTheLastDayItIsKnownToHaveLeft() {
        let take = take()
        let november = now.addingTimeInterval(-30 * 24 * hour), yesterday = now.addingTimeInterval(-24 * hour)
        let saved = operation(of: take, [.photoLibrary(assetID: "a")], countedAt: november)
        #expect(finish([take], [saved])?.date == november)
        #expect(finish([take], [saved], records: [ShareRecord(takeID: take.id, date: now, platforms: [.tiktok], topic: nil)])?.date == now)
        #expect(finish([take], [saved, operation(of: take, [.tikTokShareKit], countedAt: yesterday)])?.date == yesterday)
        // Made again yesterday under November's count: only a delivery of its own says it left again.
        let again = operation(of: take, [.tikTokShareKit], countedAt: november, createdAt: yesterday)
        #expect(finish([take], [saved, again])?.date == yesterday)
        #expect(finish([take], [saved, operation(of: take, [], countedAt: november, createdAt: yesterday)])?.date == november)
        #expect(finish([take])?.date == nil)
    }
}
