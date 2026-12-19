//
//  UpgradeFrom103ExportTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video exported in 1.0.3 is the same video in this build (`ExportFingerprint`): it stays counted, so sharing it again costs no other
/// free export (nor asks for Pro once they are used), and its file is reused while it is there. Each fingerprint here is the one 1.0.3
/// gave the export, written by 1.0.3 (`upgrade-1.0.3-fingerprints.json`).
@MainActor
@Suite("Upgrade from 1.0.3: exports")
struct UpgradeFrom103ExportTests {
    private typealias Fixture = Upgrade103Fixture

    /// The recording 1.0.3 fingerprinted: not there, so its stamp is the same on both sides.
    private let source = URL(fileURLWithPath: "/nonexistent/upgrade/take.mov")

    private struct Case: Decodable {
        let name: String
        let takeID: UUID
        let fingerprint: String
        /// The edit as 1.0.3 wrote it for its fingerprint (dates in seconds since 1970); empty without an edit.
        let text: String
    }

    private func cases() throws -> [Case] {
        try JSONDecoder().decode([Case].self, from: Fixture.data("fingerprints"))
    }

    /// The export settings each case was made with in 1.0.3.
    private func options(_ name: String, edit: TakeEdit?) -> ExportOptions {
        switch name {
        case "everything-burned-1080": ExportOptions(aspect: .square, edit: edit, burnsInCaptions: true, shortSide: 1080)
        case "everything-plain": ExportOptions(aspect: .square, edit: edit)
        case "draft": ExportOptions(aspect: .square, edit: edit, burnsInCaptions: true)
        default: ExportOptions(aspect: .portrait, edit: edit)
        }
    }

    private func edit(_ item: Case) throws -> TakeEdit? {
        guard !item.text.isEmpty else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(TakeEdit.self, from: Data(item.text.utf8))
    }

    @Test func everyExportKeepsTheFingerprint1_0_3GaveIt() throws {
        let all = try cases()
        #expect(all.count == 6)
        for item in all {
            let made = ExportFingerprint.make(takeID: item.takeID, source: source, options: options(item.name, edit: try edit(item)))
            #expect(made == item.fingerprint, "\(item.name): another video for this build")
        }
    }

    /// The take's edit as the library reads it from `takes.json`, not only as the fingerprint wrote it.
    @Test func theSavedEditIsTheVideo1_0_3Exported() throws {
        let takes = try JSONDecoder.library.decode([Take].self, from: Fixture.data("takes"))
        let edit = try #require(takes.first { $0.id == Fixture.id(204) }?.edit)
        let exported = try #require(try cases().first { $0.name == "everything-burned-1080" })
        #expect(ExportFingerprint.make(takeID: Fixture.id(204), source: source, options: options(exported.name, edit: edit)) == exported.fingerprint)
    }

    /// The ledger 1.0.3 left says the video was counted: this build says so too, and charges nothing for sharing it again.
    @Test func aVideoCounted1_0_3IsStillCounted() throws {
        let folder = try Fixture.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "upgrade-ledger-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let quota = UsageQuotaService(counter: InMemoryExportCountStore(count: UsagePolicy.freeExports), defaults: defaults)
        let ledger = ExportLedgerService(store: FileExportLedgerStore(url: folder.appending(path: "ExportLedger.json")), quota: quota, directory: folder)
        let takes = try JSONDecoder.library.decode([Take].self, from: Fixture.data("takes"))
        let edit = try #require(takes.first { $0.id == Fixture.id(204) }?.edit)
        let fingerprint = ExportFingerprint.make(takeID: Fixture.id(204), source: source, options: options("everything-burned-1080", edit: edit))
        #expect(ledger.isCounted(fingerprint: fingerprint), "the free exports used up, sharing it again would ask for Pro")
    }

    /// What this build writes of an edit 1.0.3 saved has nothing 1.0.3 didn't write: a key that appears from nowhere makes it another video.
    @Test func theEditsTextHasNothingNew() throws {
        for item in try cases() {
            guard let edit = try edit(item), let text = ExportFingerprint.text(of: edit) else { continue }
            let old = try JSONSerialization.jsonObject(with: Data(item.text.utf8))
            let new = try JSONSerialization.jsonObject(with: Data(text.utf8))
            let added = Fixture.lost(new, in: old)
            #expect(added.isEmpty, "\(item.name): \(added)")
        }
    }
}
