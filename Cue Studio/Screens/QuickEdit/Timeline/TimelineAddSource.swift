//
//  TimelineAddSource.swift
//  Cue Studio
//

import Foundation

/// What the timeline's "+" offers (owner, 16/12/2026): the part that was missing recorded now, or a video picked from the iPhone's photos,
/// from Files or from the creator's other takes.
nonisolated enum TimelineAddSource: String, CaseIterable, Identifiable, Sendable {
    case camera, photos, files, takes

    var id: Self { self }

    var label: String {
        switch self {
        case .camera: String(localized: "Camera")
        case .photos: String(localized: "Photos")
        case .files: String(localized: "Files")
        case .takes: String(localized: "Your takes")
        }
    }

    var symbol: String {
        switch self {
        case .camera: "video"
        case .photos: "photo.on.rectangle"
        case .files: "folder"
        case .takes: "film.stack"
        }
    }
}
