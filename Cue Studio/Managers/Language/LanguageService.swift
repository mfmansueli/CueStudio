//
//  LanguageService.swift
//  Cue Studio
//

import Foundation

/// The three languages Cue keeps apart (Settings › Language & Region):
/// - the **app language**, what Cue's interface is in;
/// - the **Voice Following language**, what Cue listens for while the creator reads;
/// - the **script language**, what new scripts are written in (each script keeps its own).
///
/// Changing one never changes another, never translates a script and never touches the iPhone's
/// language. An iPhone in Italian can run Cue in English for a script in Portuguese read aloud in
/// Portuguese.
@MainActor
@Observable
final class LanguageService {
    /// What the creator picked for the interface; nil follows the iPhone.
    private(set) var appLanguage: CueLanguage?
    /// What the interface shows now: `appLanguage`, else the iPhone's language when Cue is
    /// translated into it, else English.
    private(set) var interfaceLanguage: CueLanguage
    /// The `.lproj` the interface is in: `interfaceLanguage`'s own, or the regional variant of it Cue has when that is the
    /// one picked or the one the iPhone's languages pick (es-419, Latin American Spanish, for an iPhone in es-MX, es-AR or
    /// es-US; LOCALIZATION.md, "Regional variants").
    private(set) var interfaceLocalization: String

    /// Nil listens in each script's language.
    var voiceFollowingLanguage: CueLanguage? {
        didSet { save(voiceFollowingLanguage, key: DefaultsKey.voiceFollowingLanguage) }
    }

    /// The language new scripts start in; nil detects it from what's written.
    var scriptLanguage: CueLanguage? {
        didSet { save(scriptLanguage, key: DefaultsKey.scriptLanguage) }
    }

    private let defaults: UserDefaults
    private let store: AppLanguageStoring

    /// - Parameter apply: makes `interfaceLanguage`, in `interfaceLocalization`, the running app's (see `AppServices`). Unit
    ///   tests leave it out, so they never change the language other tests read strings in.
    init(defaults: UserDefaults = .standard, store: AppLanguageStoring, apply: (CueLanguage, String) -> Void = { _, _ in }) {
        self.defaults = defaults
        self.store = store
        let chosen = store.chosenLocalization.flatMap(CueLanguage.matching(interfaceLocalization:))
        let interface = Self.interfaceLanguage(chosen: chosen, store: store)
        let localization = Self.localization(of: interface, picked: chosen == nil ? store.systemLocalization : store.chosenLocalization)
        appLanguage = chosen
        interfaceLanguage = interface
        interfaceLocalization = localization
        voiceFollowingLanguage = Self.load(key: DefaultsKey.voiceFollowingLanguage, from: defaults)
        scriptLanguage = Self.load(key: DefaultsKey.scriptLanguage, from: defaults)
        apply(interface, localization)
    }

    // MARK: - App language

    /// The locale SwiftUI and `String(localized:)` resolve the interface in.
    var interfaceLocale: Locale { Locale(identifier: interfaceLocalization) }

    /// The iPhone's own languages, most preferred first (never the interface's): where the creator's
    /// regional variants come from. The device's country is never read for content.
    var systemLanguages: [String] { store.systemLanguages }

    // MARK: - Voice Following

    /// What Voice Following listens for with `script`. The interface language never takes part.
    func speechRequest(for script: Script?) -> SpeechLanguageRequest {
        SpeechLanguageRequest(
            voiceFollowing: voiceFollowingLanguage,
            scriptLanguage: script?.language,
            scriptText: script?.text ?? "",
            systemLanguages: store.systemLanguages
        )
    }

    // MARK: - Captions and Clean Up

    /// What a take is heard in for captions and Clean Up: the script's language, or read from its
    /// text on Auto-detect; a take without a script, the Script Language new scripts start in, else
    /// the iPhone's. Neither Voice Following's language nor the interface's takes part.
    func captionRequest(for script: Script?) -> SpeechLanguageRequest {
        SpeechLanguageRequest(
            voiceFollowing: nil,
            scriptLanguage: script == nil ? scriptLanguage : script?.language,
            scriptText: script?.text ?? "",
            systemLanguages: store.systemLanguages
        )
    }

    /// The languages a take without a script is most likely spoken in, for captions to hear its first seconds in each
    /// (`SpokenLanguageIdentifier`): the one `captionRequest(for: nil)` hears first, the iPhone's languages, the interface's and
    /// English, four at most. None for a take with a script: it was read in the script's language.
    func likelySpokenLanguages(for script: Script?) -> [CueLanguage] {
        guard script == nil else { return [] }
        var languages: [CueLanguage] = []
        if let first = SpeechLocaleResolver.target(for: captionRequest(for: nil))?.language { languages.append(first) }
        languages += store.systemLanguages.compactMap(CueLanguage.matching(languageCode:))
        languages += [interfaceLanguage, .english]
        var seen = Set<CueLanguage>()
        return Array(languages.filter { seen.insert($0).inserted }.prefix(Self.likelySpokenLanguageLimit))
    }

    /// Each language costs a fraction of a second to hear (`TranscriberLanguageListener`).
    static let likelySpokenLanguageLimit = 4

    // MARK: - Dictation

    /// What an idea spoken into the empty Scripts card is heard in: the language the script will be
    /// written in (`ScriptRequestFactory` decides it the same way), so what is said and what comes
    /// back agree. The Script Language when one is set; else the language of what is already typed
    /// there (three words or more); else the interface's. Voice Following's language never takes part.
    func dictationRequest(existingText: String) -> SpeechLanguageRequest {
        if let scriptLanguage { return .language(scriptLanguage) }
        let typed = existingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.split(whereSeparator: \.isWhitespace).count >= 3 || WordSegmenter.containsUnspacedScript(typed),
           LanguageDetector.language(in: typed, preferring: store.systemLanguages) != nil {
            // Read from the text, so the creator's own variant (en-GB over en-US) is kept, as in captions.
            return .detect(text: typed, systemLanguages: store.systemLanguages)
        }
        return .language(interfaceLanguage)
    }

    /// When Voice Following listens for `script` in another language than its captions do (a
    /// Voice Following language picked in Language & Region), which two. Nil when they agree.
    func languageConflict(for script: Script?) -> SpeechLanguageConflict? {
        guard let script, let listening = voiceFollowingLanguage,
              let captions = script.language ?? LanguageDetector.language(in: script.text),
              captions != listening else { return nil }
        return SpeechLanguageConflict(voiceFollowing: listening, captions: captions)
    }

    // MARK: - Storage

    private static func interfaceLanguage(chosen: CueLanguage?, store: AppLanguageStoring) -> CueLanguage {
        chosen ?? CueLanguage.matching(interfaceLocalization: store.systemLocalization) ?? .english
    }

    /// `picked` (one of the app's `.lproj`s) when it is `language` or a regional variant of it, else `language`'s own `.lproj`
    /// (an iPhone in a language Cue doesn't have runs Cue in English, in `en`).
    private static func localization(of language: CueLanguage, picked: String?) -> String {
        guard let picked, CueLanguage.matching(interfaceLocalization: picked) == language else { return language.interfaceLocalization }
        return picked
    }

    private func save(_ language: CueLanguage?, key: String) {
        if let language {
            defaults.set(language.rawValue, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func load(key: String, from defaults: UserDefaults) -> CueLanguage? {
        defaults.string(forKey: key).flatMap(CueLanguage.init(rawValue:))
    }
}
