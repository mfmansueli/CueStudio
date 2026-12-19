//
//  SamplePartsVideo.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// `-uiTestPartsVideo [draft|missing|tries]`, with the sample takes: "3 morning habits" as a video recorded in two parts never put together
/// (Take 1 reads the first half of the script, Take 2 the rest; Take 3 isn't there). `draft`: each part has a draft of an edit of its own
/// (a filter), as a part edited alone leaves. `missing`: Take 1 reads the first third and Take 2 the last, so the middle is a part not
/// recorded yet (Next part in the review, Record › in Before you edit). `tries`: Take 3 is there too and reads the second half to its end, so
/// Take 2, which stops in the middle of a sentence of it, is another take of that part (2 takes › in Before you edit, `TryPreviewUITests`).
/// For the ways into the editor (`TakeReviewPartsUITests`) and the words at every text size (`PartsWordsSizesCaptureTests`).
struct SamplePartsVideo {
    enum Kind: String {
        case plain, draft, missing, tries
    }

    let kind: Kind

    init?(arguments: [String]) {
        guard let flag = arguments.firstIndex(of: "-uiTestPartsVideo") else { return nil }
        let asked = arguments.indices.contains(flag + 1) ? arguments[flag + 1] : ""
        kind = Kind(rawValue: asked) ?? .plain
    }

    func seed(_ takes: inout [Take]) {
        let script = SampleScripts.morningHabits
        takes.removeAll { $0.scriptID == script.id && $0.number > (kind == .tries ? 3 : 2) }
        let words = ScriptWords(text: script.text, language: script.language)
        // "Ten squats, a quick stretch, a walk around the block.": stopped before "a walk".
        let midSentence = words.tokens.firstIndex(of: "stretch").map { words.place(ofWord: $0 + 1) }
        let middle = words.place(ofWord: words.count / 2)
        let firstEnd = kind == .missing ? words.place(ofWord: words.count / 3) : middle
        let secondStart = kind == .missing ? words.place(ofWord: words.count * 2 / 3) : middle
        let video = TakeVideoKey.firstVideo(of: script.id, platform: script.platform)
        for index in takes.indices where takes[index].scriptID == script.id {
            let first = takes[index].number == 1
            takes[index].isBest = false
            takes[index].isEdited = false
            takes[index].isExported = false
            takes[index].platform = script.platform
            takes[index].scriptVersion = script.version
            takes[index].scriptReference = script
            let stopsShort = kind == .tries && takes[index].number == 2 ? midSentence : nil
            takes[index].reading = TakeReading(
                start: first ? .top : secondStart, end: first ? firstEnd : stopsShort ?? words.place(ofWord: words.count), followedVoice: true
            )
            takes[index].part = TakePart(video: video)
        }
    }

    func seed(_ drafts: InMemoryQuickEditDraftStore, with takes: [Take]) {
        guard kind == .draft else { return }
        for take in takes where take.scriptID == SampleScripts.morningHabits.id {
            var edit = QuickEditViewModel.startingEdit(for: take)
            edit.filter = .warm
            drafts.save(QuickEditDraft(takeID: take.id, edit: edit, playhead: 0, history: EditHistory(), savedAt: .now))
        }
    }
}
#endif
