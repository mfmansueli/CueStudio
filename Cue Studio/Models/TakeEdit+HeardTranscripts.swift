//
//  TakeEdit+HeardTranscripts.swift
//  Cue Studio
//

import Foundation

/// What listening heard in another language than the lines' is kept aside, never thrown away: a language picked by mistake and undone
/// brings back the words the lines were made from, without hearing the take again.
nonisolated extension TakeEdit {
    /// Kept aside for each recording at most (each one a whole recording's words).
    static let setAsideLimit = 3

    /// This edit saying what its lines were heard in (`captionsHeardIn`), from the transcripts it has: lines made outside the editor (the
    /// review, an export) and edits saved before it was kept come with their transcripts alone. An edit without lines stays as it is.
    var sayingWhatLinesWereHeardIn: TakeEdit {
        guard !captions.isEmpty else { return self }
        var known = self
        known.captionsHeardIn = CaptionsHeardIn(take: captionTranscript, sources: sourceTranscripts)
        return known
    }

    /// What listening just heard, in place of what was heard before: one in another language than the new one of its recording is set
    /// aside, so an undo can bring it back (`useTranscripts`).
    mutating func hear(take: CaptionTranscript?, others: [CaptionTranscript]) {
        let heard = [take].compactMap(\.self) + others
        func isHeard(_ transcript: CaptionTranscript) -> Bool {
            heard.contains { $0.sourceID == transcript.sourceID && $0.languageCode == transcript.languageCode }
        }
        for old in [captionTranscript].compactMap(\.self) + sourceTranscripts where !isHeard(old) { setAside(old) }
        // Heard again in a language: the newest words in it are the ones in use.
        setAsideTranscripts.removeAll(where: isHeard)
        captionTranscript = take
        sourceTranscripts = others
    }

    /// The transcripts `heard` says the lines go with, from those set aside, when the ones in use are in another language. One never
    /// kept aside (an edit saved before) leaves what is there.
    mutating func useTranscripts(heardIn heard: CaptionsHeardIn) {
        if let wanted = heard.take, captionTranscript?.languageCode != wanted, let kept = takeAside(source: nil, language: wanted) {
            if let current = captionTranscript { setAside(current) }
            captionTranscript = kept
        }
        for (key, wanted) in heard.sources {
            guard let id = UUID(uuidString: key) else { continue }
            let index = sourceTranscripts.firstIndex { $0.sourceID == id }
            if let index, sourceTranscripts[index].languageCode == wanted { continue }
            guard let kept = takeAside(source: id, language: wanted) else { continue }
            if let index { setAside(sourceTranscripts.remove(at: index)) }
            sourceTranscripts.append(kept)
        }
    }

    private mutating func setAside(_ transcript: CaptionTranscript) {
        setAsideTranscripts.removeAll { $0.sourceID == transcript.sourceID && $0.languageCode == transcript.languageCode }
        setAsideTranscripts.append(transcript)
        let same = setAsideTranscripts.indices.filter { setAsideTranscripts[$0].sourceID == transcript.sourceID }
        if same.count > Self.setAsideLimit, let oldest = same.first { setAsideTranscripts.remove(at: oldest) }
    }

    private mutating func takeAside(source: UUID?, language: String) -> CaptionTranscript? {
        guard let index = setAsideTranscripts.firstIndex(where: { $0.sourceID == source && $0.languageCode == language }) else { return nil }
        return setAsideTranscripts.remove(at: index)
    }
}
