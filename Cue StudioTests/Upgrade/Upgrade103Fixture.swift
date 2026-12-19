//
//  Upgrade103Fixture.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What Cue 1.0.3 (the App Store's build before 1.0.4) saved, written once by 1.0.3's own types and stores and frozen, never rewritten
/// (`Fixtures/Upgrade/upgrade-1.0.3-*.json`): scripts in eleven languages, takes of every kind (a whole one starred, one stopped inside
/// its script, an edited and exported one, freestyle, imported, one whose script is gone), two drafts, the export ledger, the share queue,
/// the notifications' state, the Logbook, a recovery note, the fingerprints 1.0.3 gave its exports and what its Takes tab showed.
enum Upgrade103Fixture {
    private final class BundleToken {}

    /// The ids the fixture was written with (`00000000-0000-0000-0000-000000000101` is script 101).
    static func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", number)) ?? UUID()
    }

    static let scriptCount = 15
    static let takeCount = 12

    static func data(_ name: String) throws -> Data {
        let file = "upgrade-1.0.3-\(name)"
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: file, withExtension: "json"), "\(file).json is not in the test bundle")
        return try Data(contentsOf: url)
    }

    static func json(_ name: String) throws -> Any {
        try JSONSerialization.jsonObject(with: data(name))
    }

    /// The files where 1.0.3 keeps them, in a folder of their own (Application Support's `Library`, `Takes`, `QuickEditDrafts` and
    /// `ExportLedger.json`).
    static func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "upgrade-1.0.3-\(UUID().uuidString)", directoryHint: .isDirectory)
        let files: [(String, String)] = [
            ("scripts", "Library/scripts.json"), ("takes", "Takes/takes.json"), ("ledger", "ExportLedger.json"),
            ("draft-edited", "QuickEditDrafts/\(id(204).uuidString).json"), ("draft-new", "QuickEditDrafts/\(id(203).uuidString).json"),
        ]
        for (name, path) in files {
            let url = root.appending(path: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data(name).write(to: url)
        }
        return root
    }

    /// UserDefaults holding what 1.0.3 kept there (the share queues, the notifications' state, the Logbook, the first voyage), in a suite of
    /// its own; `removePersistentDomain(forName:)` with the name when done.
    static func defaults() throws -> (defaults: UserDefaults, suite: String) {
        let suite = "upgrade-1.0.3-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        for key in [DefaultsKey.shareQueues, DefaultsKey.notificationState, DefaultsKey.logbook, DefaultsKey.firstVoyage] {
            defaults.set(try data("defaults-\(key)"), forKey: key)
        }
        return (defaults, suite)
    }

    /// Files whose names start with `prefix` in `folder`: the copies a store keeps aside when it couldn't read something.
    static func copies(_ prefix: String, in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []).filter { $0.hasPrefix(prefix) }
    }

    // MARK: - Nothing lost

    /// Every value 1.0.3 wrote that `new` doesn't hold the same, by its path ("[3].edit.captions[0].text"). Lists of plain values are
    /// compared in any order (sets are written in the order they happen to be in); keys only `new` has are fine.
    static func lost(_ old: Any, in new: Any, at path: String = "") -> [String] {
        if let old = old as? [String: Any] {
            guard let new = new as? [String: Any] else { return [path] }
            return old.keys.sorted().flatMap { key in
                new[key].map { lost(old[key] as Any, in: $0, at: "\(path).\(key)") } ?? ["\(path).\(key)"]
            }
        }
        if let old = old as? [Any] {
            guard let new = new as? [Any], new.count == old.count else { return [path] }
            if !old.contains(where: { $0 is [String: Any] || $0 is [Any] }) {
                return old.map { "\($0)" }.sorted() == new.map { "\($0)" }.sorted() ? [] : [path]
            }
            return old.indices.flatMap { lost(old[$0], in: new[$0], at: "\(path)[\($0)]") }
        }
        return (old as? NSObject) == (new as? NSObject) ? [] : [path]
    }
}
