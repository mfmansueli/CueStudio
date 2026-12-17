//
//  CaptionsHeard.swift
//  Cue Studio
//

import Foundation

/// What listening to each recording an edit plays gave, put together: every line marked with the recording it was heard in, in
/// the order they're said, and each recording's transcript. The editor's captions and the ones made at export read it the same way.
nonisolated struct CaptionsHeard: Equatable, Sendable {
    private(set) var lines: [CaptionCue] = []
    /// The take's own transcript (the recording with no source).
    private(set) var takeTranscript: CaptionTranscript?
    /// The other recordings' transcripts.
    private(set) var others: [CaptionTranscript] = []
    /// Languages a script used that no recording could be heard in, each once.
    private(set) var unheardLanguages: [String] = []

    /// `outcomes`: each recording (nil: the take) and how listening to it ended. One without lines adds nothing.
    init(_ outcomes: [(source: UUID?, outcome: CaptionOutcome)]) {
        for (source, outcome) in outcomes {
            guard case .captions(let found, var transcript) = outcome else { continue }
            transcript.sourceID = source
            for code in transcript.unheardLanguages ?? [] where !unheardLanguages.contains(code) { unheardLanguages.append(code) }
            lines += found.map { line in
                var tagged = line
                tagged.sourceID = source
                return tagged
            }
            if source == nil { takeTranscript = transcript } else { others.append(transcript) }
        }
        lines.sort { $0.start < $1.start }
    }
}
