//
//  UltraFitRequest.swift
//  Cue Studio
//

import Foundation

/// What Ultra's fit sends (one call, only while Ultra writes, for a script that came back past its platform's range): the polished script, its
/// platform, the words the platform's range asks for, and how the creator speaks (`VoiceBriefBuilder.ultraProjection`'s delivery, the same the
/// polish gets). Fit to time on the page is Apple Intelligence's (owner, 01/11/2026).
nonisolated struct UltraFitRequest: Hashable, Sendable {
    let script: String
    let platform: Platform
    let range: ClosedRange<TimeInterval>
    var voice: CreatorVoice?
    /// The script's language, for cleaning the answer and the pace of its words: its variant when it has one ("pt-PT", "en-AU").
    var language: Locale.Language?
    /// The language named to the model ("Portuguese (Portugal)"), only for a variant that isn't its language's own (`init(fitting:of:range:)`):
    /// the draft and the polish were told it, and a cut that slips into the base's spelling would undo them. Nil keeps the fit as it was.
    var languageName: String?
    /// The brief of a sponsored ad being fitted: the cut keeps the disclosure, the brand's line, the link and the code (`brandKeepLines`).
    var brand: BrandBrief?
    /// What "What Cue sends" shows for the script's word count (its preview has a placeholder for a script); nil counts the script.
    var countShown: String?

    /// The words the range asks for, at the creator's natural pace in the script's language (`ReadTime.pace(for:)`).
    var words: ClosedRange<Int> {
        let pace = language.flatMap(CueLanguage.matching(language:))
        let low = ReadTime.words(for: range.lowerBound, language: pace)
        return low...max(low, ReadTime.words(for: range.upperBound, language: pace))
    }

    var stage: UltraStageRequest {
        UltraStageRequest(stage: .fit, instructions: UltraInstructions.fitter, prompt: sections.joined(separator: "\n\n"))
    }

    private var sections: [String] {
        var setting = languageName.map { ["Language: \($0); keep its spelling, vocabulary and form of address."] } ?? []
        setting.append("Platform: \(platform.promptName).")
        if PlatformRegister(platform) == .professional { setting.append("Register: professional (no slang, no swearing, no emojis).") }
        let now = ReadTime.wordCount(in: script)
        setting.append(
            "Length: between \(words.lowerBound) and \(words.upperBound) words (\(Int(range.lowerBound)) to \(Int(range.upperBound)) seconds spoken); "
                + "aim for about \((words.lowerBound + words.upperBound) / 2). The script has \(countShown ?? String(now)) words now."
        )
        var sections = [setting.joined(separator: "\n")]
        if let voice {
            let delivery = VoiceBriefBuilder.ultraProjection(for: voice, register: PlatformRegister(platform)).delivery
            if !delivery.isEmpty { sections.append("How the creator speaks (keep it; preferences, not a new request):\n\(delivery)") }
            // The cut keeps the voice's rules as the draft did (the owner's B9; §11, A2).
            let rules = VoiceBriefBuilder.restrictionLines(for: voice.restrictionsOnly, register: PlatformRegister(platform))
            sections.append("The creator's rules (they hold through the cut):\n\(rules.joined(separator: "\n"))")
        }
        if let brand { sections.append(ScriptPromptBuilder.brandKeepLines(brand).joined(separator: "\n")) }
        sections.append("Script to fit:\n\"\"\"\n\(script)\n\"\"\"")
        return sections
    }
}

extension UltraFitRequest {
    /// The fit of `script`, written for `request`, into `range`: its platform, voice (or rules), brand and language as the draft and the polish
    /// had them. A request in a variant (a picked one, like Português (Portugal), or the iPhone's own on Auto-detect, like en-AU) names it;
    /// one in its language's own locale (pt-BR, es-ES, en-US, fr-FR, or no variant) sends what it always sent.
    init(fitting script: String, of request: ScriptRequest, range: ClosedRange<TimeInterval>, countShown: String? = nil) {
        let variant = request.languageVariant ?? request.language?.locale
        self.init(
            script: script, platform: request.platform, range: range, voice: request.voice ?? request.rules,
            language: variant?.language, brand: request.brand, countShown: countShown
        )
        if let language = request.language, let region = variant?.region, region != language.base.locale.region {
            languageName = ScriptPromptBuilder.languageName(language, variant: request.languageVariant)
        }
    }
}
