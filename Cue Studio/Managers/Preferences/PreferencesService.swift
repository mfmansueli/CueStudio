//
//  PreferencesService.swift
//  Cue Studio
//

import Foundation
import UIKit

/// Prompter and camera settings, kept between sessions. These are the creator's defaults: the
/// Creator Setup (`creatorSetup`) plus how the prompter looks. A recording session reads them
/// through `SessionSetupService`, which never writes a recommendation or a one-take change back.
@MainActor
@Observable
final class PreferencesService {
    var prompter: PrompterSettings {
        didSet { store(prompter, key: DefaultsKey.prompterSettings) }
    }

    var camera: CameraSettings {
        didSet { store(camera, key: DefaultsKey.cameraSettings) }
    }

    /// The creator's own cues, on the script page's cues bar after the board's four (oldest first).
    var customCues: [String] {
        didSet { defaults.set(customCues, forKey: DefaultsKey.customCues) }
    }

    /// The script page's Cues switch: whether the page draws the cue tags (on until the creator turns it off). The teleprompter has
    /// its own (`PrompterSettings.showsCues`).
    var showsCuesOnPage: Bool {
        didSet { defaults.set(showsCuesOnPage, forKey: DefaultsKey.showsCuesOnPage) }
    }

    /// The recorder has said once that Automatic records past connected AirPods (`AutomaticMicrophone`); the mic pill keeps naming the
    /// mic in use after that.
    var toldAutomaticMicrophone: Bool {
        didSet { defaults.set(toldAutomaticMicrophone, forKey: DefaultsKey.toldAutomaticMicrophone) }
    }

    /// The quality last picked in Export options, for the next videos (nil until one is picked; `TakeReviewViewModel.quality`).
    var exportQuality: ExportQuality? {
        didSet { defaults.set(exportQuality?.rawValue, forKey: DefaultsKey.exportQuality) }
    }

    /// Takes with an export running now.
    var exportsInFlight: Set<UUID> {
        didSet { Self.store(exportsInFlight, key: DefaultsKey.exportsInFlight, in: defaults) }
    }

    /// Takes whose export was still running when Cue last stopped (closed from the app switcher, or ended by iOS), until
    /// their review says so.
    var stoppedExports: Set<UUID> {
        didSet { Self.store(stoppedExports, key: DefaultsKey.stoppedExports, in: defaults) }
    }

    private let defaults: UserDefaults
    /// An iPad (or a Mac running the iPad app): the prompter's first look is the iPad's (`PrompterSettings.firstUse(regularWidth:)`).
    private let regularWidth: Bool

    /// An iPad or a Mac running the iPad app, whose screens are regular width.
    static var isRegularWidthDevice: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    init(defaults: UserDefaults = .standard, regularWidth: Bool = PreferencesService.isRegularWidthDevice) {
        self.defaults = defaults
        self.regularWidth = regularWidth
        prompter = Self.load(PrompterSettings.self, key: DefaultsKey.prompterSettings, from: defaults)
            ?? PrompterSettings.firstUse(regularWidth: regularWidth)
        camera = Self.load(CameraSettings.self, key: DefaultsKey.cameraSettings, from: defaults) ?? CameraSettings()
        customCues = defaults.stringArray(forKey: DefaultsKey.customCues) ?? []
        showsCuesOnPage = defaults.object(forKey: DefaultsKey.showsCuesOnPage) as? Bool ?? true
        toldAutomaticMicrophone = defaults.bool(forKey: DefaultsKey.toldAutomaticMicrophone)
        exportQuality = defaults.string(forKey: DefaultsKey.exportQuality).flatMap(ExportQuality.init(rawValue:))
        // An export still marked as running belongs to the last time Cue ran: it stopped with it.
        stoppedExports = Self.ids(DefaultsKey.stoppedExports, in: defaults).union(Self.ids(DefaultsKey.exportsInFlight, in: defaults))
        exportsInFlight = []
        Self.store(stoppedExports, key: DefaultsKey.stoppedExports, in: defaults)
        Self.store([], key: DefaultsKey.exportsInFlight, in: defaults)
        // The reading line's first-time tip and the old full script editor are gone; so is what they left behind.
        defaults.removeObject(forKey: DefaultsKey.legacyReadingLineTipSeen)
        defaults.removeObject(forKey: DefaultsKey.legacyScriptEditorTextSize)
        resetLowReadingLineOnce()
    }

    /// A line farther than this below the lens (about a third of the screen) puts the text box in the middle of it, not near the top.
    static let lowestUsualLineOffset: Double = 260

    /// Once, in v30: a reading line saved lower than that (from the old Settings slider) is cleared, so the box opens near the top
    /// again, where Cue recommends. From then on the prompter remembers whatever the creator sets (`SessionSetupService.rememberReadingLayout`).
    private func resetLowReadingLineOnce() {
        guard !defaults.bool(forKey: DefaultsKey.readingLineResetV30) else { return }
        defaults.set(true, forKey: DefaultsKey.readingLineResetV30)
        guard let offset = prompter.readingLineOffset, offset > Self.lowestUsualLineOffset else { return }
        prompter.readingLineOffset = nil
        store(prompter, key: DefaultsKey.prompterSettings)
    }

    // MARK: - Creator Setup

    /// How the creator usually records: camera, microphone, quality, format and the teleprompter
    /// defaults. Stored inside `camera` and `prompter`, so there is one copy of each value.
    var creatorSetup: CreatorSetup {
        get { CreatorSetup(camera: camera, prompter: prompter) }
        set {
            let camera = newValue.applied(to: self.camera)
            if camera != self.camera { self.camera = camera }
            let prompter = newValue.applied(to: self.prompter)
            if prompter != self.prompter { self.prompter = prompter }
        }
    }

    /// "Reset my setup": every camera and recording option (lens, microphone, quality, frame, safe zone, grid, countdown…) and the
    /// teleprompter go back to Cue's defaults. Scripts, takes and edits stay.
    func resetCreatorSetup() {
        camera = CameraSettings()
        resetPrompter()
    }

    func resetPrompter() {
        prompter = PrompterSettings.firstUse(regularWidth: regularWidth)
    }

    // MARK: - Storage

    private func store<Value: Encodable>(_ value: Value, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private static func ids(_ key: String, in defaults: UserDefaults) -> Set<UUID> {
        Set((defaults.stringArray(forKey: key) ?? []).compactMap(UUID.init(uuidString:)))
    }

    private static func store(_ ids: Set<UUID>, key: String, in defaults: UserDefaults) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: key)
    }

    /// A settings blob from an older build that no longer decodes falls back to the defaults.
    private static func load<Value: Decodable>(_ type: Value.Type, key: String, from defaults: UserDefaults) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
