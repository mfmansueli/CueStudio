//
//  ScriptAIService+DraftBounds.swift
//  Cue Studio
//

import Foundation

/// How much of a script the model may answer, and what of an answer that stopped early is still a script.
extension ScriptAIService {
    /// Tokens the answer may take: three a word of the longest script the request asks the model for (more than the platform's own, `askedWords`), and
    /// room for the structure around it. Cut short, a script written for the doubled ask came back with its last block unfinished.
    static func responseTokens(for request: ScriptRequest, on route: AIModelRoute = .onDevice) -> Int {
        if route == .privateCloud, request.durationPolicy == .informative { return 4_096 }
        let words = ScriptPromptBuilder.askedRange(for: request.targetRange, on: route, language: request.language).high
        return min(route == .privateCloud ? AIRequestPolicy.cloudResponseTokens : 1_800, max(600, words * 3 + 350))
    }

    /// The script out of an answer that stopped before it was complete: needs at least two blocks with text and half
    /// the words asked for (or one block with most of them), and not more than twice what was asked, so a few lines before a failure, or a block that
    /// ran on, are never passed off as a script.
    static func rescued(_ partial: ScriptDraft.PartiallyGenerated?, request: ScriptRequest) -> ScriptDraft? {
        guard let partial else { return nil }
        let blocks = (partial.blocks ?? []).compactMap { block -> ScriptDraft.Block? in
            guard let text = block.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return ScriptDraft.Block(label: block.label ?? "", text: text)
        }
        let words = blocks.reduce(0) { $0 + ReadTime.wordCount(in: CueParser.stripCues($1.text)) }
        let low = ReadTime.words(for: request.targetRange.lowerBound, language: request.language)
        let high = ScriptPromptBuilder.askedRange(for: request.targetRange, language: request.language).high
        guard words >= max(15, low / 2), words <= high * 2 else { return nil }
        // One block alone is a script only when it holds most of one: measured on an iPhone 15 Pro the model sometimes put the whole script in its first
        // block and stopped (103 to 120 words), and sometimes ran on in it without end (more than a thousand), which is not one.
        guard blocks.count >= 2 || Double(words) >= Double(low) * 0.7 else { return nil }
        return ScriptDraft(title: partial.title ?? "", blocks: blocks, statesFacts: partial.statesFacts ?? false)
    }

    /// The words of a draft as it arrives (blocks still being written included).
    static func words(in partial: ScriptDraft.PartiallyGenerated) -> Int {
        (partial.blocks ?? []).reduce(0) { $0 + ReadTime.wordCount(in: $1.text ?? "") }
    }

    /// How often the words of a draft being written are counted for the percentage.
    static let countInterval: Duration = .milliseconds(200)
}
