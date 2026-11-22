//
//  IdeaLocaleTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where the creator's ideas are for (`IdeaLocale`): a base interface's own country, as always; a regional interface's own variant from the
/// iPhone's list, else the variant's country; never the base's (an es-419 interface never gets Spain's ideas).
@Suite("IdeaLocale")
struct IdeaLocaleTests {
    @Test(arguments: [
        // A base interface keeps its own, whatever the list says.
        (CueLanguage.spanish, ["es-AR"], "es-ES"), (.portugueseBrazil, ["pt-PT"], "pt-BR"), (.english, ["en-GB"], "en-US"),
        (.french, ["fr-CA"], "fr-FR"),
        // A regional interface: the creator's own variant, never the base's country.
        (.spanishMexico, ["es-AR", "en-US"], "es-AR"), (.spanishMexico, ["es-ES"], "es-MX"), (.spanishMexico, [], "es-MX"),
        (.spanishMexico, ["es-ES", "es-CO"], "es-CO"), (.portuguesePortugal, ["pt-BR"], "pt-PT"), (.portuguesePortugal, ["pt-AO"], "pt-AO"),
        (.englishUK, ["en-US", "en-AU"], "en-AU"), (.englishUK, ["en-US"], "en-GB"), (.frenchCanada, ["fr-FR"], "fr-CA"),
        (.frenchCanada, ["fr-CA"], "fr-CA"),
    ] as [(CueLanguage, [String], String)])
    func theIdeasAreForTheCreatorsOwnCountry(interface: CueLanguage, list: [String], expected: String) {
        #expect(IdeaLocale.resolve(interface: interface, systemLanguages: list).identifier(.bcp47) == expected)
    }

    @Test func aModelThatDoesntWriteTheCountryIsAskedTheLanguageAlone() {
        #expect(IdeaLocale.languageOnly(Locale(identifier: "es-AR")).identifier(.bcp47) == "es")
        #expect(IdeaLocale.languageOnly(Locale(identifier: "pt-PT")).identifier(.bcp47) == "pt")
    }
}
