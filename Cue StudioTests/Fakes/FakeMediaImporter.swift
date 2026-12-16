//
//  FakeMediaImporter.swift
//  Cue StudioTests
//

import Foundation
import PhotosUI
import SwiftUI
@testable import Cue_Studio

/// Hands back `media` for any pick (tests call `addMedia` directly; this only stands in), and
/// `audio` for any sound file.
@MainActor
final class FakeMediaImporter: EditMediaImporting {
    var media = ImportedMedia(kind: .photo, fileName: "photo.jpg", aspect: 1, duration: nil)
    /// How far it says it got before handing `media` back.
    var progressSteps: [Double] = []
    /// Waits (like a video coming from iCloud) until the import is cancelled, then throws `CancellationError`.
    var waitsUntilCancelled = false

    /// Runs while a photo or video is being copied in (the call is suspended): what the creator does meanwhile.
    var whileImportingMedia: (() -> Void)?

    func importMedia(_ item: PhotosPickerItem, progress: @escaping @MainActor (Double) -> Void) async throws -> ImportedMedia {
        for step in progressSteps { progress(step) }
        if let whileImportingMedia {
            await Task.yield()
            whileImportingMedia()
        }
        if waitsUntilCancelled {
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
            throw CancellationError()
        }
        return media
    }

    /// What `importVideo` hands back; nil throws, like a file that can't be read.
    var video: ImportedMedia? = ImportedMedia(kind: .video, fileName: "file.mov", aspect: 9.0 / 16, duration: 6, hasSound: true)
    private(set) var importedVideos: [URL] = []

    func importVideo(from url: URL) async throws -> ImportedMedia {
        importedVideos.append(url)
        guard let video else { throw EditMediaImportError.unreadable }
        return video
    }

    /// What `importAudio` hands back; nil throws, like a file that can't be read.
    var audio: ImportedAudio? = ImportedAudio(fileName: "song.m4a", title: "Morning song", duration: 95)
    private(set) var importedAudio: [URL] = []
    /// Runs while a sound file is being copied in (the call is suspended): what the creator does meanwhile.
    var whileImportingAudio: (() -> Void)?

    func importAudio(from url: URL) async throws -> ImportedAudio {
        importedAudio.append(url)
        await Task.yield()
        whileImportingAudio?()
        guard let audio else { throw EditMediaImportError.unreadableSound }
        return audio
    }
}
