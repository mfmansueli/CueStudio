//
//  TakeVideoImporting.swift
//  Cue Studio
//

import Foundation
import PhotosUI
import SwiftUI

/// Copies a video picked in Photos (or dropped on Takes) to a file of its own, to become a take to edit (`TakeLibraryService.importVideo`).
@MainActor
protocol TakeVideoImporting {
    /// The video copied, with its length, upright size and frame rate. Throws `CancellationError` when stopped, and when the file
    /// can't be read (nothing left behind then).
    func importVideo(_ item: PhotosPickerItem, progress: @escaping @MainActor (Double) -> Void) async throws -> ImportedTakeVideo

    /// A video already copied into `EditMediaFiles` (dropped on Takes), read for its length, upright size and frame rate. One that can't
    /// be read throws, and its copy goes.
    func readVideo(copiedTo url: URL) async throws -> ImportedTakeVideo
}
