//
//  ContinuationData.swift
//  Cue StudioTests
//

import Foundation
@testable import Cue_Studio

/// Scripts and takes for the tests of where the next take starts and which takes play (`TakeParts`).
enum ContinuationData {
    /// A video id for takes without a script.
    static let video = UUID()
    /// The takes' recording times, a minute apart from 14/11/2023: before any take a test records now, as the takes of a library are.
    static let recordedBefore = Date(timeIntervalSince1970: 1_700_000_000)

    /// About 90 seconds in Portuguese, in four parts that are easy to tell apart, each closing with nearly the same sentence: the script the
    /// owner tries the recorder with, on the iPhone too (`TakeContinuationDeviceTests`).
    static let portuguese = """
    Primeira parte: a ideia. Todo vídeo bom começa com uma ideia simples, daquelas que cabem em uma frase. Eu anoto a minha em um \
    caderno azul, sempre antes do café da manhã. Se a ideia não cabe em uma frase, ela ainda não está pronta. Então eu corto, corto \
    de novo, e respiro fundo antes de continuar.

    Segunda parte: o cenário. Eu gravo perto da janela, porque a luz do dia deixa o rosto mais natural. Tiro da mesa tudo o que \
    distrai: copo, cabo, papel, chave. O fundo verde é uma planta de verdade, e ela se chama Jussara. Quando está tudo no lugar, eu \
    respiro fundo antes de continuar.

    Terceira parte: a gravação. Eu não tento acertar tudo de uma vez só. Gravo um pedaço, paro, bebo água e penso no próximo. Se eu \
    erro uma palavra, repito a frase inteira com calma. Ninguém percebe o corte quando a frase começa do começo. E, entre um pedaço e \
    outro, eu respiro fundo antes de continuar.

    Última parte: a montagem. Eu junto os pedaços na ordem e corto os silêncios. Depois coloco as legendas, porque muita gente assiste \
    sem som. No final, eu vejo o vídeo uma vez, do início ao fim, sem mexer em nada. Se eu sorrir, ele está pronto. Agora me conta: \
    qual vai ser a sua primeira ideia?
    """

    static func script(_ text: String = portuguese, language: CueLanguage? = .portugueseBrazil) -> Script {
        TestData.script(text: text, platform: .reels, language: language)
    }

    /// Where `phrase` first starts in `script`; nil is the script's end.
    static func place(_ phrase: String?, in script: Script) -> ScriptPlace {
        let words = ScriptWords(text: script.text, language: script.language)
        guard let phrase else { return words.place(ofWord: words.count) }
        let wanted = ScriptWords.tokens(in: phrase, language: script.language)
        let found = words.tokens.indices.first { words.tokens[$0...].starts(with: wanted) }
        precondition(found != nil, "“\(phrase)” isn't in the script")
        return words.place(ofWord: found ?? 0)
    }

    /// A take of `script` that started at the words `start` (nil: the top) and stopped right before the words `stop` (nil: its end).
    static func take(
        _ number: Int, of script: Script, from start: String? = nil, until stop: String?, heard: Bool = true, video: UUID? = nil
    ) -> Take {
        var take = TestData.take(scriptID: script.id, number: number, recordedAt: recordedBefore.addingTimeInterval(Double(number) * 60))
        take.platform = script.platform
        take.scriptVersion = script.version
        take.scriptReference = script
        take.reading = TakeReading(start: start.map { place($0, in: script) } ?? .top, end: place(stop, in: script), followedVoice: heard)
        // Unless a test says another, the script's first video for its network: the one its takes from before are in too.
        take.part = TakePart(video: video ?? TakeVideoKey.firstVideo(of: script.id, platform: script.platform))
        return take
    }

    /// Quick edit's Done on `takes[holder]` after it offered every take of the video (`TakeEdit.partsSeen`): the parts are one video.
    static func putTogether(_ takes: inout [Take], holder: Int) {
        var edit = takes[holder].edit ?? TakeEdit(sourceDuration: takes[holder].duration, aspect: takes[holder].aspect)
        edit.partsSeen = takes.map(\.id)
        takes[holder].edit = edit
        takes[holder].isEdited = true
    }

    /// A take from before takes noted what they read, `share` of the script's read time long.
    static func oldTake(_ number: Int, of script: Script, share: Double) -> Take {
        var take = take(number, of: script, until: nil)
        take.reading = nil
        take.part = nil
        take.duration = ReadTime.seconds(for: script.text, language: script.language) * share
        return take
    }

    /// The words the script goes on with at `place`, to read in a test what the creator would.
    static func words(at place: ScriptPlace?, in script: Script, count: Int = 3) -> String {
        guard let place else { return "the top" }
        let words = ScriptWords(text: script.text, language: script.language)
        return words.tokens[words.word(at: place)...].prefix(count).joined(separator: " ")
    }
}
