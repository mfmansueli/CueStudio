//
//  InterfaceLocale.swift
//  Cue Studio
//

import Foundation
import Synchronization

/// The locale of Cue's interface language (Settings › Language & Region), for strings resolved
/// outside SwiftUI views (`String(localized:)` everywhere, from any thread). SwiftUI views read it
/// from the environment instead. Set by `LanguageService` through `AppServices`; nil until then,
/// which resolves strings the way Foundation does on its own (unit tests, previews).
nonisolated enum InterfaceLocale {
    private static let storage = Mutex<Locale?>(nil)

    static var current: Locale? {
        get { storage.withLock { $0 } }
        set { storage.withLock { $0 = newValue } }
    }

    /// The locale text written in `language` is looked up in: the interface's when the interface is that language as Cue has
    /// it (an es-MX script on an es-419 interface), else the language's own `.lproj`. A script in another variant of the
    /// interface's language reads its own (an es-ES script on an es-419 interface reads `es`, a pt-BR one on pt-PT reads `pt`).
    static func locale(writing language: CueLanguage) -> Locale {
        locale(writing: language, interface: current)
    }

    /// `locale(writing:)` for an interface in `interface` (nil before `LanguageService` sets one).
    static func locale(writing language: CueLanguage, interface: Locale?) -> Locale {
        if let interface, CueLanguage.matching(interfaceLocalization: interface.identifier(.bcp47)) == language { return interface }
        return Locale(identifier: language.interfaceLocalization)
    }
}

extension Locale {
    /// Numbers, dates and times in the interface language, with the iPhone's region ("en" in Italy
    /// formats as English in Italy). Use for any `formatted(…)` shown in the interface.
    nonisolated static var interface: Locale {
        guard let language = InterfaceLocale.current?.language else { return .current }
        return interface(writing: language, on: .current)
    }

    /// The interface's locale for `language` on an iPhone whose own locale is `system`: its region, and the digits chosen in
    /// Settings › Language & Region › Numbers when the interface writes the iPhone's language (Western digits in Arabic,
    /// « ar_SA@numbers=latn »: « قبل ٥ ساعات » and « ١× » beside timers reading « 00:19 », the Arabic store pictures, 20/11).
    /// Another language keeps its own digits: Arabic-Indic chosen for Arabic never reaches an English interface.
    nonisolated static func interface(writing language: Locale.Language, on system: Locale) -> Locale {
        var components = Locale.Components(languageCode: language.languageCode, script: language.script, languageRegion: language.region)
        components.region = system.region
        let chosen = Locale.Components(locale: system)
        if let numbers = chosen.numberingSystem, chosen.languageComponents.languageCode == language.languageCode {
            components.numberingSystem = numbers
        }
        return Locale(components: components)
    }
}
