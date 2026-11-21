//
//  SpeechLanguageRequest.swift
//  Cue Studio
//

import Foundation

/// The language Voice Following (and captions, and Clean Up) listens for, before asking the device
/// what it can recognize (`SpeechLocaleResolver`).
nonisolated enum SpeechLanguageRequest: Hashable, Sendable {
    /// Listen in this language, and only this one.
    case language(CueLanguage)
    /// Listen in the language the text is written in (a script on Auto-detect), in the creator's
    /// regional variant when one of `systemLanguages` (the iPhone's, never the interface's) has it.
    /// With no text (a freestyle take), the iPhone's first language.
    case detect(text: String, systemLanguages: [String])

    /// The Voice Following language wins; "Same as script" uses the script's, and a script on
    /// Auto-detect is read from its text. The interface language never takes part.
    init(voiceFollowing: CueLanguage?, scriptLanguage: CueLanguage?, scriptText: String, systemLanguages: [String]) {
        if let language = voiceFollowing ?? scriptLanguage {
            self = .language(language)
        } else {
            self = .detect(text: scriptText, systemLanguages: systemLanguages)
        }
    }

    /// What a recording found to be spoken in `spoken` (`SpokenLanguageIdentifier`, among `LanguageService.likelySpokenLanguages`)
    /// is heard in. A language picked stays as picked. On Auto-detect a regional variant (the creator's own, from their iPhone's
    /// list) is heard as Auto-detect hears it: the variant first, Cue's default for the language after (pt-PT, then pt-BR), so a
    /// variant this iPhone can't hear never leaves the take without captions. A language Auto found is heard in it, as before.
    func hearing(_ spoken: CueLanguage) -> SpeechLanguageRequest {
        guard case .detect = self, spoken.isRegionalVariant else { return .language(spoken) }
        return .detect(text: "", systemLanguages: [spoken.localeIdentifier])
    }

    /// Before Language & Region existed: the script's language, read from its text, in the
    /// iPhone's regional variant. Kept as the default for code that has no settings to read.
    static func script(_ script: Script?) -> SpeechLanguageRequest {
        SpeechLanguageRequest(
            voiceFollowing: nil, scriptLanguage: script?.language,
            scriptText: script?.text ?? "", systemLanguages: Locale.preferredLanguages
        )
    }
}
