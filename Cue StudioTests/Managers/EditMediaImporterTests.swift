//
//  EditMediaImporterTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A video picked in Files (the timeline's "+" › Files).
@MainActor
@Suite("Edit media importer")
struct EditMediaImporterTests {
    /// Cancel ends the wait at once (a video still in iCloud Drive would be waited for until it came) and is told as a cancellation,
    /// not as a video that can't be read.
    @Test func aCancelledVideoFromFilesEndsAsCancelled() async throws {
        let picked = URL.temporaryDirectory.appending(path: "picked-\(UUID().uuidString).mov")
        try Data([0]).write(to: picked)
        defer { try? FileManager.default.removeItem(at: picked) }
        let importing = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await EditMediaImporter().importVideo(from: picked)
        }
        await #expect(throws: CancellationError.self) { try await importing.value }
    }

    @Test func aFileThatIsNoVideoIsRefused() async throws {
        let picked = URL.temporaryDirectory.appending(path: "picked-\(UUID().uuidString).mov")
        try Data([0]).write(to: picked)
        defer { try? FileManager.default.removeItem(at: picked) }
        await #expect(throws: (any Error).self) { try await EditMediaImporter().importVideo(from: picked) }
    }
}
