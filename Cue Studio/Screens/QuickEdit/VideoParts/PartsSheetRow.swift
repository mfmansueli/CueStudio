//
//  PartsSheetRow.swift
//  Cue Studio
//

import Foundation

/// One row of Before you edit: a part of the video, by its first words, with the takes that say it, or a part not recorded yet.
nonisolated struct PartsSheetRow: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case recorded
        /// Not recorded yet: Record › opens the recorder at these words.
        case notRecorded(ScriptPlace)
    }

    let id: String
    /// The part's first sentence, as written.
    let opening: String
    /// The takes that say it: the one that stands for it first, then the others, newest first. Empty when it isn't recorded.
    let takes: [Take]
    /// Why the first stands among the others; nil when there is no true reason to give.
    let reason: TryReason?
    let kind: Kind
    /// In the video unless the creator unticks it; a stretch only a take left out of the video says starts out of it.
    let startsIncluded: Bool
    /// Most of what its take reads was rewritten in the script since: `opening` is what the script says there now.
    var isRewritten = false
    /// The words it plays when its take plays in pieces (`TakeParts.Part.spoken`, in the text the take read); nil: the take whole.
    var words: Range<Int>?
    /// How long its piece plays when its take plays in pieces (`TakeParts.seconds`, as Takes counts it); nil: the take whole.
    var seconds: TimeInterval?
    /// Its takes heard stopping inside one of its sentences, before its end (`PartsSheetPlan.stoppedMidSentence`): "Stopped mid-sentence".
    var stoppedMidSentence: Set<UUID> = []
    /// Its takes that say another of the parts whole too (`PartsSheetPlan.sayingAnotherPart`): throwing one away would lose more than a take of
    /// this part.
    var saysAnotherPart: Set<UUID> = []

    var isRecorded: Bool { kind == .recorded }

    /// The most recent of its takes.
    var newest: Take? { takes.max { $0.recordedAt < $1.recordedAt } }
}
