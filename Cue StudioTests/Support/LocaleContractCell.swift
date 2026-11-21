//
//  LocaleContractCell.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// One cell of the locale contract (`LocaleContractGoldenTests`): a creator (a `QualityProfiles` voice, whole or off), how the script language was
/// set (picked in Language & Region, or Auto-detect), the iPhone's languages and the `.lproj` its interface runs in, and the idea typed on the card.
nonisolated struct LocaleContractCell: Sendable {
    /// Language & Region's script language: the profile's language picked, or Auto-detect (nil).
    enum Mode: String, Sendable {
        case manual, auto
    }

    let id: String
    let profile: QualityProfile
    /// `.full` or `.none` (My Cue Voice off).
    let condition: QualityProfile.Condition
    let mode: Mode
    /// The iPhone's languages, most preferred first (`AppLanguageStoring.systemLanguages`).
    let preferredLanguages: [String]
    /// The `.lproj` iOS picks for the interface ("pt", "es-419").
    let interfaceLocalization: String
    /// What the creator typed on the card: the profile's first idea unless the cell is about one too short to read a language from.
    let idea: String

    init(
        id: String, profile: QualityProfile, condition: QualityProfile.Condition, mode: Mode, preferredLanguages: [String],
        interfaceLocalization: String, idea: String? = nil
    ) {
        self.id = id
        self.profile = profile
        self.condition = condition
        self.mode = mode
        self.preferredLanguages = preferredLanguages
        self.interfaceLocalization = interfaceLocalization
        self.idea = idea ?? profile.ideas[0]
    }

    /// The script language Language & Region holds for this cell.
    var scriptLanguage: CueLanguage? { mode == .manual ? profile.language : nil }
}
