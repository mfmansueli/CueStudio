//
//  PrompterViewModel+Continuation.swift
//  Cue Studio
//

import Foundation

/// Where in the script a take starts and stops (`TakeReading`), kept as a place in the text and never as a scroll offset.
extension PrompterViewModel {
    /// The script cut into words for one text and language, kept: it is asked when a take starts and stops and when a mode is entered.
    struct CountedWords {
        let text: String
        let language: CueLanguage?
        let words: ScriptWords
    }

    /// The words the script is counted in, the ones recognition follows while it does.
    func currentWords() -> ScriptWords? {
        guard let script else { return nil }
        if followsSpeech { return scriptWords.count > 0 ? scriptWords : nil }
        if let countedWords, countedWords.text == script.text, countedWords.language == script.language {
            return countedWords.words.count > 0 ? countedWords.words : nil
        }
        let words = ScriptWords(text: script.text, language: script.language)
        countedWords = CountedWords(text: script.text, language: script.language, words: words)
        return words.count > 0 ? words : nil
    }

    /// The word on the guide now, in this mode's layout.
    func wordOnTheGuide() -> Int? {
        guard !paragraphFrames.isEmpty, let words = currentWords() else { return nil }
        return words.wordIndex(
            atOffset: engine.offset, paragraphFrames: paragraphFrames, lineHeight: lineHeight, endOffset: engine.endOffset
        )
    }

    // MARK: - What a take reads

    /// The next word to read: the one after the last word heard while recognition follows (the text on screen runs a little ahead of it,
    /// `SpeechLead`), else the one the text was put at, else the one on the guide.
    private var placeBeingRead: ScriptPlace? {
        if followsSpeech { return scriptWords.place(ofWord: speechTracker.position) }
        if let layoutAnchor { return layoutAnchor.words.place(ofWord: layoutAnchor.word) }
        guard let words = currentWords(), let word = wordOnTheGuide() else { return nil }
        return words.place(ofWord: word)
    }

    /// The camera started recording: the take starts at the word on the line. At the text's end `play` goes back to the top first.
    func noteTakeStart() {
        guard let words = currentWords() else {
            takeReading = nil
            return
        }
        let start = engine.isAtEnd && layoutAnchor == nil ? .top : placeBeingRead ?? .top
        takeReading = TakeReading(
            start: start, end: start, followedVoice: followsSpeech, startsOver: words.word(at: start) == 0 && !recordsForEdit
        )
    }

    /// The take stopped, however it did: where it got to. Asked before anything moves the text or lets go of recognition.
    func noteTakeEnd() {
        guard takeReading != nil, let words = currentWords(), let place = placeBeingRead else { return }
        takeReading?.followedVoice = followsSpeech
        takeReading?.end = !followsSpeech && hasReadTheLastLine(of: words) ? words.place(ofWord: words.count) : place
    }

    /// A text that only scrolls stops with its last line on the guide, which says nothing of its words: read, if the take scrolled there, or
    /// waited there for half the time they take (a take that starts on the last line never scrolls).
    private func hasReadTheLastLine(of words: ScriptWords) -> Bool {
        guard engine.isAtEnd else { return false }
        guard let layoutAnchor else { return true }
        let left = Double(words.count - min(words.count, layoutAnchor.word))
        return Double(recordingSeconds) * ReadTime.wordsPerMinute(speed: session.prompter.speed) / 60 >= left / 2
    }
}
