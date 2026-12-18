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

    /// The language the creator last picked as the one spoken in a video: the next takes without a script are likely in it too, on an
    /// iPhone that doesn't list it (`likelySpokenLanguages`).
    private(set) var lastSpokenLanguage: CueLanguage?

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
        lastSpokenLanguage = Self.load(key: DefaultsKey.lastSpokenLanguage, from: defaults)
        apply(interface, localization)
    }

    // MARK: - App language

    /// The locale SwiftUI and `String(localized:)` resolve the interface in.
    var interfaceLocale: Locale { Locale(identifier: interfaceLocalization) }

    /// The language Find inspiration's ideas are written in: the interface's, as a language (a regional interface's ideas are its
    /// language's, as before it had a variant of its own).
    var ideasLanguage: CueLanguage { interfaceLanguage.base }

    /// Where those ideas are for (`IdeaLocale`): a regional interface's own variant in the iPhone's list (es-AR on an es-419 interface), else
    /// the interface's locale.
    var ideasLocale: Locale { IdeaLocale.resolve(interface: interfaceLanguage, systemLanguages: store.systemLanguages) }

    /// The interface's language as Settings names it, in itself: the running `.lproj`'s name, so an es-419 interface is
    /// "Español (Latinoamérica)" (what iOS Settings shows) for every iPhone that runs it, never one country's.
    var interfaceDisplayName: String {
        Self.displayName(of: interfaceLanguage, localization: interfaceLocalization)
    }

    /// `interfaceDisplayName` for `language` running in `localization`: its own name, unless the `.lproj` stands for more than
    /// the language's region: Latin America's `es-419` for es-MX, and plain `en`, `es` and `fr`, which every English, Spanish or
    /// French iPhone without a variant of its own runs ("English", not "English (United States)", for an iPhone in Ireland).
    /// Brazil's `pt` stays "Português (Brasil)", as it always read.
    static func displayName(of language: CueLanguage, localization: String) -> String {
        let hasVariant = language.isRegionalVariant || CueLanguage.allCases.contains { $0.isRegionalVariant && $0.base == language }
        guard hasVariant, language != .portugueseBrazil,
              localization.caseInsensitiveCompare(language.localeIdentifier) != .orderedSame else {
            return language.nativeName
        }
        let locale = Locale(identifier: localization)
        guard let name = locale.localizedString(forIdentifier: localization) else { return language.nativeName }
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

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

    /// The languages a take without a script is most likely spoken in, for captions and Clean Up to hear a few seconds of it in each
    /// (`SpokenLanguageIdentifier`): the one `captionRequest(for: nil)` hears first, the one last picked for a video, the iPhone's
    /// languages, the interface's and English, four at most, each language once (an iPhone in en-GB and en-US doesn't spend two of the four on English), in
    /// the creator's own variant of it when their iPhone lists one Cue has (pt-PT, en-GB, es-MX, fr-CA: the take is then heard
    /// in it, `TakeEditService`), else as the language. The interface's language counts as the language: an es-419 interface
    /// says the creator reads Spanish, not Mexico's. None for a take with a script: it was read in the script's language.
    func likelySpokenLanguages(for script: Script?) -> [CueLanguage] {
        guard script == nil else { return [] }
        let listed = store.systemLanguages.compactMap(CueLanguage.matching(languageCode:))
        var languages: [CueLanguage] = []
        if let target = SpeechLocaleResolver.target(for: captionRequest(for: nil)), let first = target.language {
            // Auto-detect names the language; the iPhone's own entry of it says which.
            languages.append(target.isDetected ? listed.first { $0.base == first } ?? first : first)
        }
        languages += [lastSpokenLanguage].compactMap(\.self) + listed + [interfaceLanguage.base, .english]
        var seen = Set<CueLanguage>()
        return Array(languages.filter { seen.insert($0.base).inserted }.prefix(Self.likelySpokenLanguageLimit))
    }

    /// Each language costs a fraction of a second to hear (`RecognizerLanguageListener`).
    static let likelySpokenLanguageLimit = 4

    /// The creator said a video is spoken in `language`.
    func rememberSpokenLanguage(_ language: CueLanguage) {
        lastSpokenLanguage = language
        save(language, key: DefaultsKey.lastSpokenLanguage)
    }

    // MARK: - Scripts that arrive written

    /// The language a script that arrives already written (imported or pasted) is saved in: the Script Language, unless the text is
    /// clearly in another language, which is then read from the text (nil, Auto-detect). English pasted with the Script Language in
    /// Portuguese stays English, so its captions and Voice Following listen in English; Portuguese pasted with Portugal's keeps pt-PT.
    /// A text too short to tell by (`LanguageDetector.weighingMinimumWords`) keeps the Script Language, and the Script Language leans
    /// the read (`LanguageDetector`'s lean), so a text that could be either, mixed, keeps it too. A script the creator writes in Cue,
    /// and a language the creator picks on a script, are theirs: this only reads text that came from elsewhere.
    func scriptLanguage(forWritten text: String) -> CueLanguage? {
        guard let scriptLanguage else { return nil }
        guard WordSegmenter.roughWordCount(of: CueParser.stripCues(text)) >= LanguageDetector.weighingMinimumWords,
              let written = LanguageDetector.language(in: text, preferring: [scriptLanguage.rawValue]) else { return scriptLanguage }
        return written.base == scriptLanguage.base ? scriptLanguage : nil
    }

    // MARK: - Dictation

    /// What an idea spoken into the empty Scripts card is heard in: the language the script will be
    /// written in (`ScriptRequestFactory` decides it the same way), so what is said and what comes
    /// back agree. The Script Language when one is set; else the language of what is already typed
    /// there (three words or more); else the interface's (`interfaceSpeechRequest`). Voice Following's
    /// language never takes part.
    func dictationRequest(existingText: String) -> SpeechLanguageRequest {
        if let scriptLanguage { return .language(scriptLanguage) }
        let typed = existingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.split(whereSeparator: \.isWhitespace).count >= 3 || WordSegmenter.containsUnspacedScript(typed),
           LanguageDetector.language(in: typed, preferring: store.systemLanguages) != nil {
            // Read from the text, so the creator's own variant (en-GB over en-US) is kept, as in captions.
            return .detect(text: typed, systemLanguages: store.systemLanguages)
        }
        return Self.interfaceSpeechRequest(interfaceLanguage, systemLanguages: store.systemLanguages)
    }

    /// What the interface's language is heard in when it stands in for what the creator will say. A regional interface is
    /// Auto-detect's way (D3): the iPhone's own variant of the language first (es-AR on an es-419 interface, so an Argentinian is
    /// never heard as Mexican), else the interface's variant (pt-PT), and the language's own (pt-BR) when the iPhone has neither,
    /// as before the variants. The other interfaces are their language, as they always were.
    static func interfaceSpeechRequest(_ interface: CueLanguage, systemLanguages: [String]) -> SpeechLanguageRequest {
        guard interface.isRegionalVariant else { return .language(interface) }
        let own = systemLanguages.filter { Locale(identifier: $0).language.languageCode?.identifier == interface.languageCode }
        return .detect(text: "", systemLanguages: own.isEmpty ? [interface.rawValue] : own)
    }

    /// When Voice Following listens for `script` in another language than its captions do (a
    /// Voice Following language picked in Language & Region), which two. Nil when they agree.
    ///
    /// A script whose language was picked is heard in that variant only, so Voice Following in another variant of it is
    /// another recognizer and says so (es-ES script, Voice Following in es-MX). A script on Auto-detect is its language in any
    /// variant (captions take the iPhone's own), so Voice Following in a variant of that language agrees with it.
    func languageConflict(for script: Script?) -> SpeechLanguageConflict? {
        guard let script, let listening = voiceFollowingLanguage else { return nil }
        if let picked = script.language {
            return picked == listening ? nil : SpeechLanguageConflict(voiceFollowing: listening, captions: picked)
        }
        guard let detected = LanguageDetector.language(in: script.text), detected != listening.base else { return nil }
        return SpeechLanguageConflict(voiceFollowing: listening, captions: detected)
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
