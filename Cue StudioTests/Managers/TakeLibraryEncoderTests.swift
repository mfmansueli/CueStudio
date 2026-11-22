//
//  TakeLibraryEncoderTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// `takes.json` is saved after every change on the main thread, and every take carries its script and its edit: only the takes
/// that changed are encoded again, and the file is still the one the whole list encodes to, byte for byte.
@MainActor
@Suite("Take library · encoding only what changed")
struct TakeLibraryEncoderTests {
    private static func library() -> [Take] {
        (0..<12).map { index in
            var take = TestData.take(scriptID: UUID(), number: index)
            take.scriptReference = TestData.script(title: "Script \(index)", text: "Hook \(index).\n\nBody.\n\nCall to action.")
            if index.isMultiple(of: 2) {
                var edit = TakeEdit(sourceDuration: 30, aspect: .portrait)
                edit.captions = (0..<8).map { line in
                    let start = Double(line) * 3
                    return CaptionCue(
                        text: "Line \(line)", start: start, end: start + 2.5,
                        words: [CaptionWord(text: "Line", start: start, end: start + 1), CaptionWord(text: "\(line)", start: start + 1, end: start + 2)]
                    )
                }
                take.edit = edit
            }
            return take
        }
    }

    @Test func theFileIsTheWholeListEncodedByteForByte() throws {
        let encoder = TakeLibraryEncoder()
        var takes = Self.library()
        #expect(try encoder.encode(takes) == JSONEncoder.library.encode(takes))
        #expect(encoder.takesEncodedLast == takes.count)
        // A change deep in an edit, a take moved, one gone, one new: still the same bytes.
        takes[4].edit?.captions[3].text = "Corrected line"
        takes.swapAt(1, 7)
        takes.remove(at: 9)
        takes.append(TestData.take(scriptID: nil, number: 99))
        #expect(try encoder.encode(takes) == JSONEncoder.library.encode(takes))
        #expect(try encoder.encode([]) == JSONEncoder.library.encode([Take]()))
    }

    @Test func onlyTheTakesThatChangedAreEncodedAgain() throws {
        let encoder = TakeLibraryEncoder()
        var takes = Self.library()
        _ = try encoder.encode(takes)
        _ = try encoder.encode(takes)
        #expect(encoder.takesEncodedLast == 0)
        takes[5].isBest = true
        _ = try encoder.encode(takes)
        #expect(encoder.takesEncodedLast == 1)
        takes[2].edit?.captions[0].text = "Changed"
        takes[8].scriptTitle = "Renamed"
        _ = try encoder.encode(takes)
        #expect(encoder.takesEncodedLast == 2)
        takes.remove(at: 0)
        _ = try encoder.encode(takes)
        #expect(encoder.takesEncodedLast == 0)
        takes.append(TestData.take(scriptID: nil, number: 50))
        _ = try encoder.encode(takes)
        #expect(encoder.takesEncodedLast == 1)
    }

    @Test func whatIsSavedIsWhatIsReadBack() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "take-encoder-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = LocalTakeRepository(directory: folder)
        var takes = Self.library()
        try repository.saveTakes(takes)
        takes[6].edit?.captions[2].text = "Saved after a correction"
        takes[3].isBest = true
        try repository.saveTakes(takes)
        #expect(try LocalTakeRepository(directory: folder).loadTakes() == takes)
    }
}
