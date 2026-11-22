//
//  QualityProfile.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The creators the script-quality measurement writes for (`ScriptQualityDeviceTests`), one per language the owner reads (English, Brazilian
/// Portuguese, Spanish; French too, outside `all`, for the locale contract; and one per regional variant, `variants`), each with My Cue Voice
/// answered in full (every question, imported writing, a pasted example, an approved script) and half-way (the essentials a creator answers in
/// the first minute), so a change is judged on what both kinds of creator get. Invented, not any real creator.
nonisolated struct QualityProfile: Sendable, CustomTestStringConvertible {
    /// How much of My Cue Voice is answered: everything, the essentials, or the voice off.
    enum Condition: String, CaseIterable, Codable, Sendable {
        case full, half, none
    }

    let language: CueLanguage
    let full: CreatorProfile
    let half: CreatorProfile
    /// Two free ideas (one that promises a number of things) and a Find inspiration brief, in the language.
    let ideas: [String]
    let brief: IdeaBrief
    /// What the creator noted lately (their Logbook): the ideas grow from it.
    let notes: [String]

    var testDescription: String { language.rawValue }

    func profile(_ condition: Condition) -> CreatorProfile {
        switch condition {
        case .full: full
        case .half: half
        case .none: { var plain = half; plain.usesVoiceInAI = false; return plain }()
        }
    }

    /// The ideas the run writes: the two free ones, then the brief as "Start with it" puts it in the composer.
    var cases: [(idea: String, brief: IdeaBrief?)] {
        ideas.map { ($0, nil) } + [(brief.composerText, brief)]
    }
}
