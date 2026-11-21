//
//  ScriptAIServiceVariantTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The regional variants (en-GB, es-MX, pt-PT, fr-CA) on Apple Intelligence's two routes, decided before anything is sent: a variant the creator
/// picked is asked of each model as itself and never written as its base; one Auto-detect found is kept on the model that writes it and left out
/// on the one that doesn't, as an answer Private Cloud Compute couldn't give is.
@Suite("ScriptAIService regional variants")
@MainActor
struct ScriptAIServiceVariantTests {
    private func service(_ capabilities: FakeAIModelCapabilities) -> ScriptAIService {
        ScriptAIService(usesPrivateCloudCompute: false, capabilities: capabilities)
    }

    private func request(_ language: CueLanguage, variant: String? = nil) -> ScriptRequest {
        ScriptRequest(
            source: .prompt("Why I quit coffee"), platform: .tiktok, voice: nil, targetRange: 30...45, language: language,
            languageVariant: variant.map(Locale.init(identifier:))
        )
    }

    private func context(source: String, variant: String? = nil, target: CueLanguage? = nil) -> RewriteContext {
        RewriteContext(
            structure: .generic, platform: .tiktok, idealRange: 30...45, language: target, sourceLanguage: Locale.Language(identifier: source),
            sourceVariant: variant.map(Locale.init(identifier:))
        )
    }

    // MARK: - The locale the models are asked about

    /// `locale(for:)` keeps the region of a variant Cue offers (pt-PT is asked as pt-PT, never as pt-BR); a region Cue has no case for is
    /// asked as the language Cue writes (es-AR as es-ES).
    @Test func aVariantIsAskedAsItselfAndAnotherRegionAsItsLanguage() {
        let brazilOnly = service(FakeAIModelCapabilities(deviceLocales: ["pt-BR", "es-ES"]))
        guard case .unsupportedLanguage(let language)? = brazilOnly.writingFailure(in: [Locale.Language(identifier: "pt-PT")]) else {
            Issue.record("pt-PT was asked as another Portuguese")
            return
        }
        #expect(language.region?.identifier == "PT")
        #expect(brazilOnly.writingFailure(in: [Locale.Language(identifier: "pt-BR")]) == nil)
        #expect(brazilOnly.writingFailure(in: [Locale.Language(identifier: "es-AR")]) == nil)
        #expect(service(FakeAIModelCapabilities(deviceLocales: ["pt-PT"])).writingFailure(in: [Locale.Language(identifier: "pt-PT")]) == nil)
    }

    /// A pt-PT script picked in Language & Region, on a device that writes only Brazilian Portuguese: told at once that Apple Intelligence can't
    /// draft in it, never written in pt-BR.
    @Test func aPickedVariantNoModelWritesIsRefusedNotWrittenAsItsBase() async {
        let service = service(FakeAIModelCapabilities(deviceLocales: ["pt-BR"]))
        do {
            _ = try await service.generate(request(.portuguesePortugal))
            Issue.record("pt-PT was written by a model that doesn't write it")
        } catch let error as ScriptAIError {
            guard case .unsupportedLanguage = error else {
                Issue.record("Expected the language error, got \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    /// Translating pt-BR into pt-PT asks for both: a model that writes only one of them can't.
    @Test func aTranslationIntoAVariantNeedsBothLocales() async {
        let service = service(FakeAIModelCapabilities(deviceLocales: ["pt-BR"]))
        do {
            _ = try await service.rewrite("Olá a todos", with: .translate, context: context(source: "pt-BR", target: .portuguesePortugal))
            Issue.record("A translation into pt-PT needs a model that writes pt-PT")
        } catch let error as ScriptAIError {
            guard case .unsupportedTranslation(_, let target) = error else {
                Issue.record("Expected the pair, got \(error)")
                return
            }
            #expect(target == CueLanguage.portuguesePortugal.localizedName)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    // MARK: - An Auto-detected variant, model by model

    @Test func anAutoVariantIsKeptOnlyOnTheModelThatWritesIt() async {
        let british = request(.english, variant: "en-GB")
        let onlyCloud = service(FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US"], cloudLocales: ["en-US", "en-GB"]))
        #expect(await onlyCloud.resolvingVariant(of: british, on: .onDevice).languageVariant == nil)
        #expect(await onlyCloud.resolvingVariant(of: british, on: .privateCloud).languageVariant?.identifier(.bcp47) == "en-GB")
        let onlyDevice = service(FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US", "en-GB"], cloudLocales: ["en-US"]))
        #expect(await onlyDevice.resolvingVariant(of: british, on: .onDevice).languageVariant?.identifier(.bcp47) == "en-GB")
        #expect(await onlyDevice.resolvingVariant(of: british, on: .privateCloud).languageVariant == nil)
        // Private Cloud Compute that couldn't answer is not sent the variant on a guess: the script is in English.
        let unanswered = service(FakeAIModelCapabilities(cloud: .available, cloudLanguages: ["en"], cloudUnknown: true))
        #expect(await unanswered.resolvingVariant(of: british, on: .privateCloud).languageVariant == nil)
        // A picked language has no variant to leave out.
        #expect(await onlyCloud.resolvingVariant(of: request(.englishUK), on: .onDevice).language == .englishUK)
    }

    /// The tools of a script on Auto-detect, on an en-GB iPhone: in British English where the model writes it, in English where it doesn't.
    @Test func aToolKeepsTheAutoVariantOnlyWhereItsModelWritesIt() async {
        let british = context(source: "en", variant: "en-GB")
        let onlyCloud = service(FakeAIModelCapabilities(cloud: .available, deviceLocales: ["en-US"], cloudLocales: ["en-US", "en-GB"]))
        #expect(await onlyCloud.resolvingVariant(of: british, on: .onDevice).writtenLanguage?.minimalIdentifier == "en")
        #expect(await onlyCloud.resolvingVariant(of: british, on: .privateCloud).writtenLanguage?.minimalIdentifier == "en-GB")
        #expect(british.paceLanguage == .english, "the pace and the plan stay the language's")
    }

    /// The variant a tool keeps is found by the rule generation reads it with: the iPhone's own variant of the language, never the language as
    /// Cue writes it, and nothing for a language the list doesn't name.
    @Test(arguments: [
        ("en", ["en-GB", "pt-BR"], "en-GB"), ("pt", ["pt-PT"], "pt-PT"), ("es", ["es-AR"], "es-AR"), ("fr", ["fr-CA", "en-CA"], "fr-CA"),
        ("es", ["es-MX"], "es-MX"), ("pt", ["pt-BR"], nil), ("es", ["es-ES"], nil), ("en", ["en-US"], nil), ("fr", ["fr-FR"], nil),
        ("pt", ["en-GB"], nil), ("en", [], nil),
    ] as [(String, [String], String?)])
    func theAutoVariantIsTheIPhonesOwn(detected: String, list: [String], expected: String?) {
        let variant = RewriteContext.autoVariant(of: Locale.Language(identifier: detected), among: list)
        #expect(variant?.identifier(.bcp47) == expected)
    }

    @Test func noLanguageReadHasNoVariant() {
        #expect(RewriteContext.autoVariant(of: nil, among: ["en-GB"]) == nil)
    }

    // MARK: - Ideas for a country other than the language's own

    /// An es-419 interface on an Argentinian iPhone (`IdeaLocale`): Argentina's ideas from the model that writes es-AR, the language alone (no
    /// country, never Spain) from one that doesn't or couldn't say (D9), and the language's own country as it always was.
    @Test func ideasForTheCreatorsCountryAreAskedOnlyWhereTheModelWritesIt() async {
        let argentina = Locale(identifier: "es-AR")
        let onlyCloud = service(FakeAIModelCapabilities(cloud: .available, deviceLocales: ["es-ES"], cloudLocales: ["es-ES", "es-AR"]))
        #expect(await onlyCloud.ideaLocale(argentina, language: .spanish, on: .privateCloud)?.identifier(.bcp47) == "es-AR")
        #expect(await onlyCloud.ideaLocale(argentina, language: .spanish, on: .onDevice)?.identifier(.bcp47) == "es")
        let unanswered = service(FakeAIModelCapabilities(cloud: .available, cloudLanguages: ["es"], cloudUnknown: true))
        #expect(await unanswered.ideaLocale(argentina, language: .spanish, on: .privateCloud)?.identifier(.bcp47) == "es")
        #expect(await onlyCloud.ideaLocale(Locale(identifier: "es-ES"), language: .spanish, on: .onDevice) == nil)
        #expect(await onlyCloud.ideaLocale(nil, language: .spanish, on: .privateCloud) == nil)
        #expect(await onlyCloud.ideaLocale(argentina, language: nil, on: .onDevice) == nil)
    }
}
