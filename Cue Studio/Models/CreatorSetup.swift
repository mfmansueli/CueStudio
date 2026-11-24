//
//  CreatorSetup.swift
//  Cue Studio
//

import Foundation

/// The Creator Setup: how the creator usually records ("This is what you usually use"). It is a
/// view over the fields of `CameraSettings` and `PrompterSettings` it owns, so capture, the
/// prompter, takes and export keep reading the settings they always did, and there is one place
/// that stores each value.
///
/// Three layers decide what a recording uses (see `SessionSetup`): a change for this take, then a
/// platform recommendation the creator accepted, then this setup. A recommendation never writes
/// here.
nonisolated struct CreatorSetup: Hashable, Sendable {
    var lens: CameraLens
    var microphone: MicrophoneChoice
    var resolution: VideoResolution
    var frameRate: FrameRate
    var aspect: AspectRatio
    /// Selfie text size in points.
    var textSize: Double
    /// Default scroll speed, on the stored scale (`ReadTime`): the natural pace, 150 words a minute, is 0.698 there and reads "1×" (`SpeedScale`).
    var speed: Double
    var readingLine: ReadingLinePlacement
    var isMirrored: Bool
    var showsSafeZones: Bool

    /// Cue's defaults when nothing is passed: front camera, automatic mic, 1080p30, 9:16.
    init(camera: CameraSettings = CameraSettings(), prompter: PrompterSettings = PrompterSettings()) {
        lens = camera.lens
        microphone = MicrophoneChoice(id: camera.microphoneID, name: camera.microphoneName)
        resolution = camera.resolution
        frameRate = camera.frameRate
        aspect = camera.aspect
        showsSafeZones = camera.showsSafeZones
        textSize = prompter.size
        speed = prompter.speed
        readingLine = ReadingLinePlacement(offset: prompter.readingLineOffset)
        isMirrored = prompter.isMirrored
    }

    // MARK: - Settings

    /// `camera` with this setup's fields; everything else (grid, countdown, codec…) as it was.
    func applied(to camera: CameraSettings) -> CameraSettings {
        var camera = camera
        camera.lens = lens
        camera.microphoneID = microphone.id
        camera.microphoneName = microphone.name
        camera.resolution = resolution
        camera.frameRate = frameRate
        camera.aspect = aspect
        camera.showsSafeZones = showsSafeZones
        return camera
    }

    /// `prompter` with this setup's fields; font, colors, window and the rest as they were.
    func applied(to prompter: PrompterSettings) -> PrompterSettings {
        var prompter = prompter
        prompter.size = textSize
        prompter.speed = speed
        prompter.readingLineOffset = readingLine.offset
        prompter.isMirrored = isMirrored
        return prompter
    }

    /// Takes the setup's fields from `camera`.
    mutating func update(from camera: CameraSettings) {
        lens = camera.lens
        microphone = MicrophoneChoice(id: camera.microphoneID, name: camera.microphoneName)
        resolution = camera.resolution
        frameRate = camera.frameRate
        aspect = camera.aspect
        showsSafeZones = camera.showsSafeZones
    }

    /// Takes the setup's fields from `prompter`.
    mutating func update(from prompter: PrompterSettings) {
        textSize = prompter.size
        speed = prompter.speed
        readingLine = ReadingLinePlacement(offset: prompter.readingLineOffset)
        isMirrored = prompter.isMirrored
    }

    // MARK: - Comparing

    /// The fields where `other` has another value.
    func fields(differingFrom other: CreatorSetup) -> Set<SetupField> {
        Set(SetupField.allCases.filter { !hasSameValue(as: other, for: $0) })
    }

    private func hasSameValue(as other: CreatorSetup, for field: SetupField) -> Bool {
        switch field {
        case .camera: lens == other.lens
        case .microphone: microphone == other.microphone
        case .format: aspect == other.aspect
        case .quality: resolution == other.resolution
        case .frameRate: frameRate == other.frameRate
        case .textSize: textSize == other.textSize
        case .speed: speed == other.speed
        case .readingLine: readingLine == other.readingLine
        case .mirror: isMirrored == other.isMirrored
        case .safeZones: showsSafeZones == other.showsSafeZones
        }
    }

    // MARK: - Labels

    /// How a field reads on screen: "Front", "4K", "30 fps", "9:16", "36 pt", "1×". The text size and the speed read as their sliders write
    /// them (Settings › Prompter, the recorder), in points and in multiples of the natural pace.
    func label(for field: SetupField) -> String {
        switch field {
        case .camera:
            return switch lens {
            case .front: String(localized: "Front")
            case .external: lens.label
            case .wide, .ultraWide, .telephoto: String(localized: "Rear")
            }
        case .microphone:
            return microphone.label
        case .format:
            return aspect.label
        case .quality:
            return resolution.label
        case .frameRate:
            return String(localized: "\(frameRate.rawValue) fps")
        case .textSize:
            return String(localized: "\(Int(textSize.rounded())) pt")
        case .speed:
            return SpeedScale.label(forSpeed: speed)
        case .readingLine:
            guard let offset = readingLine.offset else { return String(localized: "Recommended") }
            return String(localized: "\(Int(offset)) pt below the camera")
        case .mirror:
            return isMirrored ? String(localized: "On") : String(localized: "Off")
        case .safeZones:
            return showsSafeZones ? String(localized: "On") : String(localized: "Off")
        }
    }

    /// The fields' labels in reading order: "9:16 · 4K · 30 fps".
    func summary(of fields: Set<SetupField>) -> String {
        BidiText.list(SetupField.allCases.filter(fields.contains).map { label(for: $0) })
    }

    /// What the recording screen shows: "4K · 9:16" (`BidiText`: from the right in Arabic).
    var captureSummary: String {
        BidiText.list([resolution.label, aspect.label])
    }
}
