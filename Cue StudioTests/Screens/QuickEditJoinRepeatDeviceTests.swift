//
//  QuickEditJoinRepeatDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

#if !targetEnvironment(simulator)
/// Decision F (1.0.4) with this iPhone's own recognizer, on links to the owner's lab takes ("1 · …" to "7 · …", two tries of each script;
/// only read): the older try is made a part that stopped two words into a sentence near its middle, the newer one the part that read
/// that sentence again from its start. Each is heard as the editor hears it (`TakeEditService.spokenWords`), and the editor puts them
/// together: the older part must end between two heard words, right before the sentence's first word, and keep the words before it;
/// an older try not heard saying the sentence's start must play whole.
/// Nothing that is said is printed: counts, times and yes or no. Printed as `JOIN REPEAT …` and in `Documents/JoinLab/repeat/repeat.txt`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device QuickEditJoinRepeatDeviceTests`.
@MainActor
@Suite(
    "Quick edit: a half sentence said twice, heard on this iPhone",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(10))
)
struct QuickEditJoinRepeatDeviceTests {
    @Test func theOlderTriesHalfSentenceIsCutAtTheWordsHeard() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("repeat")
        let links = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(links) }
        let catalog = JoinLabMedia.catalog()
        let scripts = try LocalScriptRepository().load().scripts
        var lines: [String] = []
        func log(_ line: String) {
            print("JOIN REPEAT \(line)")
            lines.append(line)
        }
        defer { try? lines.joined(separator: "\n").write(to: folder.appending(path: "repeat.txt"), atomically: true, encoding: .utf8) }
        let hearing = TakeEditService()
        var checked = 0
        for number in 1...7 {
            let tries = JoinLabMedia.indices(ofCase: number, in: catalog).sorted { catalog[$0].recorded < catalog[$1].recorded }
            guard tries.count >= 2, let id = catalog[tries[0]].script, let script = scripts.first(where: { $0.id.uuidString == id }) else {
                log("case \(number): no two tries with their script")
                continue
            }
            let language = SpeechLanguageRequest.language(script.language ?? .portugueseBrazil)
            let older = links[tries[0]], newer = links[tries[1]]
            guard let heard = await hearing.spokenWords(ofVideoAt: older, language: language, script: script.text), heard.count > 12,
                  let heardNewer = await hearing.spokenWords(ofVideoAt: newer, language: language, script: script.text) else {
                log("case \(number): not heard on this iPhone")
                continue
            }
            let sentences = ScriptSentences(text: script.text, language: script.language)
            // The sentence starting nearest the middle with at least four words, stopped two words in.
            let middle = sentences.count / 2
            guard let start = (0..<sentences.count).map({ sentences.sentence(around: $0) })
                .filter({ $0.count >= 4 && $0.lowerBound > 2 }).min(by: { abs($0.lowerBound - middle) < abs($1.lowerBound - middle) })?.lowerBound
            else {
                log("case \(number): no sentence of four words or more")
                continue
            }
            let outcome = try await join(older, newer, heard: (heard, heardNewer), script: script, at: start)
            // The heard words of the older try matched to the script, as the editor matches them, to say which is the sentence's first.
            let tokens = sentences.words.tokens
            let first = heard.firstIndex { ScriptWords.tokens(in: $0.text, language: script.language).first == tokens[start] && $0.start > outcome.end - 2 }
            let inside = heard.contains { $0.start < outcome.end - 0.02 && $0.end > outcome.end + 0.02 }
            let kept = heard.filter { $0.end <= outcome.end + 0.02 }.count
            let before = first.map { heard[$0].start >= outcome.end - 0.02 } ?? false
            log(String(
                format: "case %d: %d words heard, sentence at word %d of %d; the older part ends at %.2f s (was %.2f), %d heard words kept; "
                    + "cut inside a word: %@; the sentence's first word after the cut: %@; %d clips, undo step: %@",
                number, heard.count, start, tokens.count, outcome.end, outcome.whole, kept, inside ? "yes" : "no",
                first == nil ? "not heard" : (before ? "yes" : "no"), outcome.clips, outcome.undoable ? "yes" : "no"
            ))
            #expect(!inside, "case \(number): the cut lands inside a heard word")
            if first != nil {
                #expect(outcome.end < outcome.whole - 0.5, "case \(number): the half sentence plays twice")
                #expect(before, "case \(number): the sentence's first word is cut into")
            } else {
                // The sentence isn't heard again in it: whatever its place says, words said once could go, so it isn't cut.
                #expect(outcome.end >= outcome.whole - 0.05, "case \(number): cut at \(outcome.end) s though the repeat isn't heard")
            }
            checked += 1
        }
        if checked == 0 { try Test.cancel("No lab case with two tries heard on this iPhone: not validated") }
    }

    private struct Outcome {
        let end: TimeInterval
        let whole: TimeInterval
        let clips: Int
        let undoable: Bool
    }

    /// The editor puts `older` (stopped two words after word `start`) and `newer` (from `start` on) together, each heard as given.
    private func join(
        _ older: URL, _ newer: URL, heard: ([CaptionWord], [CaptionWord]), script: Script, at start: Int
    ) async throws -> Outcome {
        let words = ScriptWords(text: script.text, language: script.language)
        func take(_ number: Int, from: Int, to: Int) -> Take {
            var take = TestData.take(scriptID: script.id, number: number, recordedAt: ContinuationData.recordedBefore.addingTimeInterval(Double(number) * 60))
            take.platform = script.platform
            take.scriptVersion = script.version
            take.scriptReference = script
            take.reading = TakeReading(start: from == 0 ? .top : words.place(ofWord: from), end: words.place(ofWord: to), followedVoice: true)
            take.part = TakePart(video: TakeVideoKey.firstVideo(of: script.id, platform: script.platform))
            return take
        }
        let first = take(1, from: 0, to: start + 2), second = take(2, from: start, to: words.count)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [first, second]))
        takes.load()
        let editor = FakeTakeEditor()
        var files: [URL] = []
        for (take, source, spoken) in [(first, older, heard.0), (second, newer, heard.1)] {
            let file = takes.videoURL(for: take)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.linkItem(at: source, to: file)
            files.append(file)
            editor.durations[file] = try await AVURLAsset(url: file).load(.duration).seconds
            editor.spoken[file] = spoken
        }
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let viewModel = QuickEditViewModel(
            take: try #require(takes.takes.first { $0.id == first.id }), takes: takes, library: library, editing: editor,
            drafts: FakeDraftStore(), toast: ToastService(), player: FakeEditPlayback(),
            mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore(),
            parts: PartsOpening(takes: [first, second], seen: [], cutsLongPauses: false)
        )
        defer {
            for file in files { try? FileManager.default.removeItem(at: file) }
            EditMediaFiles.remove(viewModel.edit.mediaFileNames.union(viewModel.importedFiles))
        }
        await viewModel.prepare()
        let segments = viewModel.edit.timeline.segments
        let home = try #require(segments.first { $0.sourceID == nil }, "the older part doesn't play")
        let whole = editor.durations[files[0]] ?? 0
        return Outcome(end: home.sourceEnd, whole: whole, clips: segments.count, undoable: viewModel.canUndo)
    }
}
#endif
