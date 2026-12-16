//
//  TakeRecoveryNote.swift
//  Cue Studio
//

import Foundation

/// What a take's recording was read from, the network it was made for and how it was framed, written next to it when the recording starts
/// (`PrompterViewModel`) and again when the library couldn't take it in (`TakeLibraryService.addTake`, which removes it once the take is
/// in): `TakeRecovery` files a leftover under its script and network at the next launch, not as a freestyle recording of no network.
nonisolated struct TakeRecoveryNote: Codable, Equatable, Sendable {
    /// Nil for a freestyle recording (it still keeps its network).
    var scriptID: UUID?
    var scriptVersion: Int?
    /// Nil in notes written before takes kept their network: the script's then.
    var platform: Platform?
    /// The frame, quality and background the take was recorded with (a recommendation used, a change for this take): the Creator Setup at
    /// the next launch may say otherwise, and a 16:9 take filed as 9:16 would export cropped. Nil in notes written before they were kept.
    var aspect: AspectRatio?
    var resolution: VideoResolution?
    var frameRate: FrameRate?
    var background: BackgroundEffect?
    /// What it read of the script: where it started, until a take that couldn't be saved says where it stopped too.
    var reading: TakeReading?
    /// The video it was recorded for, so it comes back among that video's takes.
    var part: TakePart?

    /// The camera settings to file the take with: `camera` (the Creator Setup) with what the note kept in place of its own.
    func settings(over camera: CameraSettings) -> CameraSettings {
        var settings = camera
        if let aspect { settings.aspect = aspect }
        if let resolution { settings.resolution = resolution }
        if let frameRate { settings.frameRate = frameRate }
        return settings
    }

    /// Its name: the recording's, and this.
    static let suffix = ".note.json"

    static func url(for recording: URL) -> URL {
        recording.deletingLastPathComponent().appending(path: recording.lastPathComponent + suffix)
    }

    /// Written for `recording`; a note that can't be written leaves the take to come back as freestyle, as before.
    func write(for recording: URL) {
        try? JSONEncoder().encode(self).write(to: Self.url(for: recording), options: .atomic)
    }

    static func read(for recording: URL) -> TakeRecoveryNote? {
        guard let data = try? Data(contentsOf: url(for: recording)) else { return nil }
        return try? JSONDecoder().decode(TakeRecoveryNote.self, from: data)
    }

    static func remove(for recording: URL) {
        try? FileManager.default.removeItem(at: url(for: recording))
    }
}
