//
//  StubStyleReader.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// A style reader for UI tests (`-uiTestStubAI`): no model, the same answer every time; with `-uiTestWriterStalls`, no answer until the
/// reading is cancelled (Import my writing's Cancel).
@MainActor
final class StubStyleReader: WritingStyleReading {
    private let stalls: Bool

    init(stalls: Bool = false) {
        self.stalls = stalls
    }

    func canRead(language: String?) -> Bool { true }

    func read(_ samples: [String], language: String?) async -> StyleReading? {
        if stalls {
            try? await Task.sleep(for: .seconds(3_600))
            return nil
        }
        return StyleReading(tones: ["casual", "confident"], topics: ["fitness"], audience: "youngAdults", humor: "little")
    }
}
#endif
