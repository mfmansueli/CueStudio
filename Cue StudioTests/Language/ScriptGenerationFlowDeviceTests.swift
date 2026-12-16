//
//  ScriptGenerationFlowDeviceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What a creator gets from the card on the main screen, end to end and with the real Apple Intelligence
/// model: the idea goes through `ScriptStarter` (the arrow), the script page writes it
/// (`ScriptDetailViewModel.write`), and the script that ends up in the library is judged: a title, a
/// body of about the length asked for, no markdown or block labels, stage cues in ASCII brackets, in the
/// language of the idea, and, with "Write in my voice" on, the creator's catchphrase when it fits.
/// A language the model doesn't write opens a blank draft with the reason and writes nothing.
///
/// Opt-in and on a device (`TEST_RUNNER_CUE_AI_E2E=1`). Whether the text is *good* to a native speaker is
/// not something a test can say: it is reported and left to a human review.
@MainActor
@Suite("Writing from the card, on this device", .serialized, .enabled(if: ProcessInfo.processInfo.environment["CUE_AI_E2E"] != nil))
struct ScriptGenerationFlowDeviceTests {
    private struct Flow {
        let starter: ScriptStarter
        let library: ScriptLibraryService
        let presentation: PresentationService
        let ideaDraft: IdeaDraftService
        let toast: ToastService
        let writer: ScriptAIService
        let profile: CreatorProfileService
        let defaults: TestDefaults
        let rules: PlatformRulesService
    }

    private func makeFlow(preferred: [String] = ["en-US"], writesInMyVoice: Bool, model: AIModelRoute? = nil) throws -> Flow {
        // A long run on a device must not lock the screen: a locked app is in the background, where the model is rate limited.
        KeepScreenAwake.enable()
        let writer = ScriptAIService(preferredModel: model)
        guard writer.availability.onDevice else {
            let reason = writer.availability.reason ?? "unknown"
            try Test.cancel("Apple Intelligence isn't available on this device: \(reason)")
        }
        let defaults = TestDefaults()
        let library = ScriptLibraryService(repository: FakeScriptRepository(), now: { .now })
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.profile.phrases.append("Hey fam")
        profile.saveVoiceSetup(niches: [.lifestyle], vocabulary: .simple, sounds: [.casual, .confident])
        _ = profile.setWritesInMyVoice(writesInMyVoice)
        let rules = TestData.rulesService()
        let languages = TestData.languages(defaults: defaults.defaults, systemLanguages: preferred)
        let presentation = PresentationService()
        let ideaDraft = IdeaDraftService()
        let toast = ToastService()
        let transition = IdeaTransitionService()
        transition.speed = 0.01
        let starter = ScriptStarter(
            library: library, profile: profile, languages: languages, presentation: presentation,
            ideaDraft: ideaDraft, transition: transition, writer: writer, toast: toast
        )
        return Flow(
            starter: starter, library: library, presentation: presentation, ideaDraft: ideaDraft, toast: toast, writer: writer,
            profile: profile, defaults: defaults, rules: rules
        )
    }

    /// Sends `idea` through the arrow and lets the page write it. Returns the script as saved, and what the card asked for.
    private func write(_ idea: String, in flow: Flow) async throws -> (script: Script, request: ScriptRequest?) {
        flow.ideaDraft.text = idea
        let id = try #require(flow.starter.write())
        let request = flow.presentation.scriptsPath.first?.writing
        if let request {
            let viewModel = ScriptDetailViewModel(
                scriptID: id, revealPause: .zero, library: flow.library,
                takes: TakeLibraryService(repository: FakeTakeRepository()),
                preferences: PreferencesService(defaults: flow.defaults.defaults), profile: flow.profile, rules: flow.rules,
                writer: flow.writer, toast: flow.toast
            )
            viewModel.write(request)
            for _ in 0..<600 where viewModel.page.isWriting {
                try await Task.sleep(for: .milliseconds(100))
            }
            print("FLOW page after writing: writing \(viewModel.page.isWriting) · toast \(flow.toast.message ?? "none")")
        }
        return (try #require(flow.library.script(id: id)), request)
    }

    nonisolated private static let ideas: [(CueLanguage, String)] = [
        (.english, "Why I stopped drinking coffee for thirty days and what changed"),
        (.portugueseBrazil, "Por que eu parei de tomar café por trinta dias e o que mudou"),
        (.spanish, "Por qué dejé de tomar café durante treinta días y qué cambió"),
        (.french, "Pourquoi j'ai arrêté le café pendant trente jours et ce qui a changé"),
        (.german, "Warum ich dreißig Tage lang keinen Kaffee getrunken habe und was sich geändert hat"),
        (.japanese, "三十日間コーヒーをやめて何が変わったのか"),
        (.chineseTraditional, "我三十天不喝咖啡之後發生了什麼改變"),
        (.dutch, "Waarom ik dertig dagen geen koffie dronk en wat er veranderde"),
    ]

    @Test(arguments: ideas)
    func theScriptThatEndsUpInTheLibraryIsAGoodOne(language: CueLanguage, idea: String) async throws {
        let flow = try makeFlow(writesInMyVoice: true)
        defer { flow.defaults.tearDown() }
        let (script, request) = try await write(idea, in: flow)
        let asked = try #require(request, "\(language.rawValue): the card didn't send the idea to the model")
        #expect(asked.language == language)
        #expect(asked.voice != nil)

        let words = ReadTime.wordCount(in: CueParser.stripCues(script.text))
        let low = ReadTime.words(for: asked.targetRange.lowerBound)
        let high = ReadTime.words(for: asked.targetRange.upperBound)
        let titleWords = script.title.split(whereSeparator: \.isWhitespace).count
        let hasMarkdown = script.text.contains("**") || script.text.contains("\n#") || script.text.hasPrefix("#")
        let usesWrongBrackets = script.text.contains("【") || script.text.contains("（pause")
        let right = OutputLanguageCheck.isPlausible(script.text, in: language)
        let catchphrase = script.text.localizedCaseInsensitiveContains("Hey fam")
        print(
            "FLOW \(language.rawValue): title “\(script.title)” (\(titleWords) words) · \(words) words for \(low)–\(high)"
                + " · language \(right) · markdown \(hasMarkdown) · catchphrase \(catchphrase) · draft \(!script.isFinished)"
                + " · “\(script.text.prefix(110))”"
        )
        #expect(!script.title.isEmpty && titleWords <= 14, "\(language.rawValue): title “\(script.title)”")
        // What the AI writes stays a draft until the creator marks it "Ready to record" (the owner's call, 20/10/2026).
        #expect(!script.text.isEmpty && !script.isFinished, "\(language.rawValue): the page said “\(flow.toast.message ?? "nothing")”")
        #expect(right, "\(language.rawValue): not in the language of the idea")
        #expect(!hasMarkdown && !usesWrongBrackets)
        // Length: the model is told the range; within a generous margin, and never empty or a runaway.
        let spaced = !language.writesWithoutSpaces
        if spaced { #expect(words >= low / 2 && words <= high * 2, "\(language.rawValue): \(words) words for \(low)–\(high)") }
    }

    /// A creator's whole story as the idea (16/12/2026: the field used to stop at 200 characters), close to the 2,000 it takes: written on the
    /// iPhone's own model and on Private Cloud Compute, with what the story tells in the script.
    @Test(arguments: [AIModelRoute.onDevice, .privateCloud])
    func aWholeStoryBecomesAScript(model: AIModelRoute) async throws {
        let flow = try makeFlow(writesInMyVoice: true, model: model)
        defer { flow.defaults.tearDown() }
        let (script, request) = try await write(Self.story, in: flow)
        let asked = try #require(request)
        #expect(asked.language == .portugueseBrazil)
        let prompt = ScriptPromptBuilder.prompt(for: asked), instructions = ScriptPromptBuilder.instructions(for: asked)
        let tokens = await OnDeviceMeasure().tokens(instructions: instructions, prompt: prompt, structure: .script) ?? -1
        let words = ReadTime.wordCount(in: CueParser.stripCues(script.text))
        let told = ["forno", "bicicleta", "broa", "Lúcia"].filter { script.text.localizedCaseInsensitiveContains($0) }
        print("STORY \(model): \(Self.story.count) characters · \(tokens) tokens · “\(script.title)” · \(words) words · tells \(told) · \(flow.toast.message ?? "")")
        print("STORY TEXT \(model):\n\(script.text)")
        #expect(words > 90, "\(model): \(words) words")
        #expect(OutputLanguageCheck.isPlausible(script.text, in: .portugueseBrazil))
        #expect(told.count >= 2, "\(model): the script leaves the story out: \(told)")
    }

    /// What a full field costs the iPhone's model in the writing that takes the most tokens.
    @Test(arguments: [CueLanguage.portugueseBrazil, .japanese])
    func aFullFieldsTokens(language: CueLanguage) async throws {
        let flow = try makeFlow(writesInMyVoice: true, model: .onDevice)
        defer { flow.defaults.tearDown() }
        let sample = language == .japanese
            ? "会社を辞めて小さなパン屋を開いた一年目の話をしたいです。最初の冬にオーブンが壊れて、毎朝自転車で配達しました。" : Self.story + " "
        let idea = String(String(repeating: sample, count: 60).prefix(IdeaPromptDraft.maxCharacters))
        let (_, sent) = try await write(idea, in: flow)
        let request = try #require(sent)
        let measure = OnDeviceMeasure()
        for (name, candidate) in [("whole", request), ("fitted", await flow.writer.fitted(request, on: .onDevice))] {
            let tokens = await measure.tokens(
                instructions: ScriptPromptBuilder.instructions(for: candidate), prompt: ScriptPromptBuilder.prompt(for: candidate), structure: .script
            ) ?? -1
            print("FULL FIELD \(language.rawValue) \(name): \(tokens) + \(ScriptAIService.responseTokens(for: candidate)) of \(measure.window ?? -1)")
        }
        let script = try #require(flow.library.scripts.first)
        print("FULL FIELD \(language.rawValue): \(script.text.count) characters written · \(flow.toast.message ?? "no message")")
        #expect(!script.text.isEmpty, "\(language.rawValue): \(flow.toast.message ?? "nothing")")
    }

    nonisolated private static let story = """
        Quero um vídeo contando como eu larguei o emprego de contadora para abrir uma padaria pequena no bairro onde cresci. Quero que seja honesto, sem \
        romantizar. Eu trabalhei onze anos no mesmo escritório e todo domingo fazia pão em casa para relaxar. Minha vizinha, a dona Lúcia, de 74 anos, foi \
        a primeira pessoa que pagou por um pão meu: ela deixou uma nota de dez reais debaixo da minha porta e um bilhete dizendo que o pão lembrava o da mãe \
        dela. Foi ali que eu comecei a pensar em vender de verdade. Juntei dinheiro por dois anos, aluguei um ponto minúsculo, sem ar-condicionado, e abri \
        numa terça-feira de chuva. No primeiro dia entraram quatro pessoas. Na terceira semana o forno quebrou e eu não tinha dinheiro para o conserto, então \
        eu assava no forno da casa da minha irmã às três da manhã e levava tudo de bicicleta, com as cestas amarradas com corda. Quase desisti. O que salvou a \
        padaria foi a broa de milho, uma receita que eu nem queria vender porque achava simples demais. Uma cliente postou uma foto e no sábado seguinte tinha \
        fila. Hoje, um ano e meio depois, eu tenho duas funcionárias, o forno é novo e a dona Lúcia tem pão de graça para sempre. O que eu quero que a pessoa \
        sinta: que dá medo mesmo, que o começo é feio, mas que a coisa que a gente acha simples demais pode ser justamente o que as pessoas querem. Não quero \
        conselho de coach nem frase de efeito. Quero que comece na cena da bicicleta de madrugada, depois volte para o escritório, e termine com a dona Lúcia. \
        Fale como eu falo com uma amiga na cozinha, com detalhes pequenos, o cheiro, o frio, o barulho da corrente da bicicleta. Meu público são mulheres de \
        30 a 50 anos que pensam em mudar de profissão e têm vergonha de contar para a família.
        """

    @Test func withoutMyVoiceTheCatchphraseIsNotSent() async throws {
        let flow = try makeFlow(writesInMyVoice: false)
        defer { flow.defaults.tearDown() }
        let (_, request) = try await write("Why I stopped drinking coffee for thirty days", in: flow)
        #expect(request?.voice == nil)
    }

    @Test(arguments: [CueLanguage.thai, .hindi, .arabic, .indonesian])
    func aLanguageTheModelDoesntWriteOpensABlankDraftWithTheReason(language: CueLanguage) async throws {
        let flow = try makeFlow(writesInMyVoice: true)
        defer { flow.defaults.tearDown() }
        let idea: String = switch language {
        case .thai: "ทำไมฉันเลิกกินกาแฟสามสิบวันแล้วชีวิตเปลี่ยนไปมาก"
        case .hindi: "मैंने तीस दिन कॉफ़ी क्यों छोड़ी और क्या बदला"
        case .arabic: "لماذا توقفت عن شرب القهوة لمدة ثلاثين يومًا وماذا تغير"
        default: "Kenapa saya berhenti minum kopi selama tiga puluh hari dan apa yang berubah"
        }
        // The model's languages grow with iOS (27.2 writes Thai on the 15 Pro): a language this iPhone's model now writes is sent to it.
        let writes = flow.writer.drafting(in: language) == .available
        let (script, request) = try await write(idea, in: flow)
        if writes {
            #expect(request != nil, "\(language.rawValue): the model writes it here, so the idea must be sent")
            print("FLOW \(language.rawValue): this iPhone's model writes it, so it was sent")
            return
        }
        #expect(request == nil, "\(language.rawValue): nothing may be sent to a model that can't write it")
        #expect(script.text.isEmpty)
        #expect(flow.toast.message == ScriptAIError.unsupportedLanguage.localizedDescription)
        print("FLOW \(language.rawValue): blank draft opened · “\(flow.toast.message ?? "")”")
    }
}
