//
//  Take.swift
//  Cue Studio
//

import Foundation

/// A recorded video. The file lives in the app's Takes folder; this is its metadata. The file is
/// referenced by name, not by URL, because the app container's path changes between installs.
nonisolated struct Take: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    /// Nil for freestyle recordings made without a script.
    var scriptID: UUID?
    /// Kept so the take still groups under a name after its script is deleted.
    var scriptTitle: String
    /// The script version that was read; editing the script later creates a new version.
    var scriptVersion: Int?
    /// Immutable reference from recording time, so later script edits never change captions.
    var scriptReference: Script?
    var number: Int
    var duration: TimeInterval
    /// When it was recorded ("createdAt").
    var recordedAt: Date = .now
    var fileName: String
    var isBest: Bool = false
    /// When it was marked best (nil: before this was kept, or never). A take recorded after it puts the video back to pick (`TakeStage`).
    var bestMarkedAt: Date?
    var resolution: VideoResolution
    var frameRate: FrameRate
    var aspect: AspectRatio
    /// The network this recording was made for (the recorder's network as it was filmed): with the script, it says which video the take is
    /// (`TakeVideoKey`). Nil only for an imported video and takes older than `TakePlatformMigration` whose script is gone.
    var platform: Platform?
    /// Changed in Quick edit (the original file is never touched).
    var isEdited: Bool = false
    /// When the creator last worked on it here, beyond recording it: its star given or taken off, an edit kept with Done (nil: before this
    /// was kept, or never). Only where its video sits in Takes goes by it (`TakeVideo.lastActivity`).
    var workedOnAt: Date?
    /// Saved or shared at least once; "Not shared" in the library means false.
    var isExported: Bool = false
    /// Quick edit's recipe, applied on top of the recording when it plays or exports.
    var edit: TakeEdit?
    /// Recorded with Cue (nil, takes from before imports) or imported from Photos.
    var origin: TakeOrigin?
    /// What of `scriptReference` it read, for the next take to go on from and for its place in the video (`TakeParts`). Nil without a
    /// script, and on takes from before it was noted.
    var reading: TakeReading?
    /// The video it belongs to. Nil on takes from before it was noted and on imported videos: each stands as it always did.
    var part: TakePart?

    init(
        id: UUID = UUID(), scriptID: UUID?, scriptTitle: String, scriptVersion: Int?, number: Int,
        duration: TimeInterval, recordedAt: Date = .now, fileName: String, isBest: Bool = false,
        resolution: VideoResolution, frameRate: FrameRate, aspect: AspectRatio, platform: Platform?,
        isEdited: Bool = false, isExported: Bool = false, edit: TakeEdit? = nil
    ) {
        self.id = id
        self.scriptID = scriptID
        self.scriptTitle = scriptTitle
        self.scriptVersion = scriptVersion
        self.number = number
        self.duration = duration
        self.recordedAt = recordedAt
        self.fileName = fileName
        self.isBest = isBest
        self.resolution = resolution
        self.frameRate = frameRate
        self.aspect = aspect
        self.platform = platform
        self.isEdited = isEdited
        self.isExported = isExported
        self.edit = edit
    }

    /// The frame the take exports in: the edit's crop, or the frame it was filmed for.
    var outputAspect: AspectRatio { edit?.aspect ?? aspect }

    /// "Take 3"; an imported video, "Imported".
    var label: String { isImported ? String(localized: "Imported") : String(localized: "Take \(number)") }

    var isFreestyle: Bool { scriptID == nil }

    /// The video this take belongs to: its script's takes for the same network, or itself alone.
    var videoKey: TakeVideoKey { TakeVideoKey(self) }

    /// A video imported from Photos to edit, not recorded with Cue.
    var isImported: Bool { origin == .imported }

    // MARK: - Coding

    /// Fields added after v1 are optional, so takes recorded by older builds still open.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        scriptID = try container.decodeIfPresent(UUID.self, forKey: .scriptID)
        scriptTitle = try container.decode(String.self, forKey: .scriptTitle)
        scriptVersion = try container.decodeIfPresent(Int.self, forKey: .scriptVersion)
        scriptReference = try container.decodeIfPresent(Script.self, forKey: .scriptReference)
        number = try container.decode(Int.self, forKey: .number)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        recordedAt = try container.decodeIfPresent(Date.self, forKey: .recordedAt) ?? .now
        fileName = try container.decode(String.self, forKey: .fileName)
        isBest = try container.decodeIfPresent(Bool.self, forKey: .isBest) ?? false
        bestMarkedAt = try container.decodeIfPresent(Date.self, forKey: .bestMarkedAt)
        resolution = try container.decode(VideoResolution.self, forKey: .resolution)
        frameRate = try container.decode(FrameRate.self, forKey: .frameRate)
        aspect = try container.decode(AspectRatio.self, forKey: .aspect)
        platform = try container.decodeIfPresent(Platform.self, forKey: .platform)
        isEdited = try container.decodeIfPresent(Bool.self, forKey: .isEdited) ?? false
        workedOnAt = try container.decodeIfPresent(Date.self, forKey: .workedOnAt)
        isExported = try container.decodeIfPresent(Bool.self, forKey: .isExported) ?? false
        // An edit that can't be read never hides the take: it opens as recorded, and the store keeps the file as it was.
        edit = container.decodeLenient(TakeEdit.self, forKey: .edit, report: decoder.decodingReport)
        origin = try? container.decodeIfPresent(TakeOrigin.self, forKey: .origin)
        reading = try? container.decodeIfPresent(TakeReading.self, forKey: .reading)
        part = try? container.decodeIfPresent(TakePart.self, forKey: .part)
    }

    func captionScript(current: Script?) -> Script? {
        if let scriptReference { return scriptReference }
        guard let current, current.id == scriptID, current.version == scriptVersion else { return nil }
        return current
    }
}
