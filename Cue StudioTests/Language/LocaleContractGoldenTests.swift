//
//  LocaleContractGoldenTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The locale contract: what Cue sends, and where, for each language and the way it was set, compared word for word with what it sent when the
/// fixtures were recorded (`Fixtures/LocaleContracts`, recorded on main db2d1062, before the regional variants). Equal is the contract, not a
/// judgement of quality: a change here is read line by line in review.
///
/// - `golden-defaults.json`: pt-BR, es-ES, en-US and fr-FR, picked in Language & Region or on Auto-detect with the iPhone in that language or with
///   no language listed, My Cue Voice whole or off. The default languages keep their prompts, routes and speech locales: it changes only with a
///   fix to what they are sent, in the commit that makes it (15/12/2026: on the device, stage cues asked in the script's language).
/// - `golden-auto-variants.json`: Auto-detect on an iPhone in en-GB, pt-PT, es-MX or fr-CA, and an es-419 interface (es-MX or es-AR listed) with
///   an idea too short to read a language from. It changes where the regional-variants plan says so, re-recorded by the commit that changes it.
///
/// Each cell's fields are what `LocaleContractCapture` builds. To record: `TEST_RUNNER_CUE_GOLDEN_RECORD=<folder outside the repository>
/// scripts/test.sh only "Cue StudioTests/LocaleContractGoldenTests"`, then copy the two files into `Fixtures/LocaleContracts`.
@MainActor
@Suite("Locale contract golden")
struct LocaleContractGoldenTests {
    private final class BundleToken {}

    /// A cell's fields, each as its lines (a diff of the fixture reads line by line); a long text already stored in an earlier field is kept
    /// once and pointed at (`reference`).
    typealias Golden = [String: [String: [String]]]

    static let referencePrefix = "=@ "

    // MARK: - The cells

    static let defaultCells: [LocaleContractCell] = {
        let languages: [(QualityProfile, String, String)] = [
            (QualityProfiles.portuguese, "pt-BR", "pt"), (QualityProfiles.spanish, "es-ES", "es"),
            (QualityProfiles.english, "en-US", "en"), (QualityProfiles.french, "fr-FR", "fr"),
        ]
        var cells: [LocaleContractCell] = []
        for (profile, locale, lproj) in languages {
            let modes: [(String, LocaleContractCell.Mode, [String])] = [
                ("manual", .manual, [locale]), ("auto", .auto, [locale]), ("autoNoList", .auto, []),
            ]
            for (name, mode, list) in modes {
                for condition in [QualityProfile.Condition.full, .none] {
                    cells.append(LocaleContractCell(
                        id: "\(locale)/\(name)/\(condition.rawValue)", profile: profile, condition: condition, mode: mode,
                        preferredLanguages: list, interfaceLocalization: lproj
                    ))
                }
            }
        }
        return cells
    }()

    static let variantCells: [LocaleContractCell] = {
        let variants: [(QualityProfile, String, String)] = [
            (QualityProfiles.english, "en-GB", "en"), (QualityProfiles.portuguese, "pt-PT", "pt"),
            (QualityProfiles.spanish, "es-MX", "es-419"), (QualityProfiles.french, "fr-CA", "fr"),
        ]
        var cells: [LocaleContractCell] = []
        for (profile, locale, lproj) in variants {
            for condition in [QualityProfile.Condition.full, .none] {
                cells.append(LocaleContractCell(
                    id: "auto[\(locale)]/\(condition.rawValue)", profile: profile, condition: condition, mode: .auto,
                    preferredLanguages: [locale], interfaceLocalization: lproj
                ))
            }
        }
        // An idea of one word says no language: the interface's is used, with the iPhone's variant of it.
        for listed in ["es-MX", "es-AR"] {
            for condition in [QualityProfile.Condition.full, .none] {
                cells.append(LocaleContractCell(
                    id: "es-419[\(listed)]/shortIdea/\(condition.rawValue)", profile: QualityProfiles.spanish, condition: condition, mode: .auto,
                    preferredLanguages: [listed], interfaceLocalization: "es-419", idea: "Café"
                ))
            }
        }
        return cells
    }()

    // MARK: - Tests

    @Test func theDefaultLanguagesSendWhatTheyAlwaysSent() async throws {
        try await check(Self.defaultCells, against: "golden-defaults")
    }

    @Test func theRegionalVariantsOnAutoSendWhatWasRecorded() async throws {
        try await check(Self.variantCells, against: "golden-auto-variants")
    }

    /// The same cell twice gives the same text: nothing in a prompt comes from a clock, a turn or a random choice.
    @Test func aCellIsTheSameEveryTimeItIsBuilt() async {
        for cell in [Self.defaultCells[0], Self.variantCells[4]] {
            let first = await LocaleContractCapture.fields(of: cell)
            let second = await LocaleContractCapture.fields(of: cell)
            #expect(first.map(\.name) == second.map(\.name), "\(cell.id)")
            #expect(first.map(\.text) == second.map(\.text), "\(cell.id)")
        }
    }

    // MARK: - Record and verify

    private func check(_ cells: [LocaleContractCell], against name: String) async throws {
        var fresh: [(cell: String, fields: [LocaleContractCapture.Field])] = []
        for cell in cells { fresh.append((cell.id, await LocaleContractCapture.fields(of: cell))) }
        if let folder = ProcessInfo.processInfo.environment["CUE_GOLDEN_RECORD"] {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoded(fresh).write(to: url)
            print("LocaleContractGoldenTests recorded \(fresh.count) cells to \(url.path)")
            return
        }
        let bundled = try #require(Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json"), "\(name).json is not in the test bundle")
        let golden = Self.resolved(try JSONDecoder().decode(Golden.self, from: Data(contentsOf: bundled)))
        var differences: [String] = []
        for (cell, fields) in fresh {
            guard let recorded = golden[cell] else {
                differences.append("\(cell): a new cell, not in \(name).json")
                continue
            }
            for field in fields {
                guard let expected = recorded[field.name] else {
                    differences.append("\(cell) · \(field.name): a new field, not in \(name).json")
                    continue
                }
                if let change = Self.difference(expected: expected, actual: field.text) { differences.append("\(cell) · \(field.name): \(change)") }
            }
            let names = Set(fields.map(\.name))
            for gone in recorded.keys.sorted() where !names.contains(gone) { differences.append("\(cell) · \(gone): no longer sent") }
        }
        let cellIDs = Set(fresh.map(\.cell))
        for gone in golden.keys.sorted() where !cellIDs.contains(gone) { differences.append("\(gone): a cell no longer built") }
        for difference in differences.prefix(40) { Issue.record("\(name): \(difference)") }
        if differences.count > 40 { Issue.record("\(name): \(differences.count - 40) more differences") }
    }

    /// Where `actual` first differs from what was recorded, line by line; nil when they are equal.
    private static func difference(expected: String, actual: String) -> String? {
        guard expected != actual else { return nil }
        let old = expected.components(separatedBy: "\n"), new = actual.components(separatedBy: "\n")
        let line = zip(old, new).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(old.count, new.count)
        let was = line < old.count ? "“\(old[line])”" : "nothing"
        let now = line < new.count ? "“\(new[line])”" : "nothing"
        return "line \(line + 1) was \(was), now \(now) (\(old.count) lines recorded, \(new.count) now)"
    }

    // MARK: - The file

    /// The cells as stored: a field of at least `sharedLength` characters that an earlier field (in the cells' order) already holds is a pointer
    /// to it, so the long texts every cell shares (Ultra's instructions, a tool's) are stored once.
    private static func encoded(_ cells: [(cell: String, fields: [LocaleContractCapture.Field])]) throws -> Data {
        var golden: Golden = [:]
        var first: [String: String] = [:]
        for (cell, fields) in cells {
            var stored: [String: [String]] = [:]
            for field in fields {
                if field.text.count >= sharedLength, let earlier = first[field.text] {
                    stored[field.name] = [referencePrefix + earlier]
                } else {
                    stored[field.name] = field.text.components(separatedBy: "\n")
                    if field.text.count >= sharedLength { first[field.text] = "\(cell) | \(field.name)" }
                }
            }
            golden[cell] = stored
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(golden) + Data("\n".utf8)
    }

    static let sharedLength = 200

    /// The stored cells with every pointer replaced by the text it points at, each field as one string.
    /// A pointer to nothing reads as itself, so the field shows as changed.
    private static func resolved(_ golden: Golden) -> [String: [String: String]] {
        golden.mapValues { fields in
            fields.mapValues { lines in
                guard lines.count == 1, lines[0].hasPrefix(referencePrefix) else { return lines.joined(separator: "\n") }
                let parts = lines[0].dropFirst(referencePrefix.count).components(separatedBy: " | ")
                guard parts.count == 2, let target = golden[parts[0]]?[parts[1]] else { return lines[0] }
                return target.joined(separator: "\n")
            }
        }
    }
}
