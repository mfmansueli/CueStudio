//
//  CaptionsHeardIn.swift
//  Cue Studio
//

import Foundation

/// The language each recording's caption lines were heard in (the take's, and a montage's other recordings' by their id): which of the
/// transcripts kept for it the lines go with. An undo step keeps it with the lines, so undoing a language picked brings back the
/// transcript the lines were made from (`TakeEdit.useTranscripts`), and the language chip, a translation, Clean up and Edit by text
/// read the lines' own words again.
nonisolated struct CaptionsHeardIn: Codable, Hashable, Sendable {
    /// The take's own lines; nil when none were heard.
    var take: String?
    /// A montage's other recordings, by id (`uuidString`: an edit written out reads the same on every launch).
    var sources: [String: String] = [:]

    init(take: CaptionTranscript?, sources: [CaptionTranscript]) {
        self.take = take?.languageCode
        for transcript in sources {
            if let id = transcript.sourceID { self.sources[id.uuidString] = transcript.languageCode }
        }
    }
}
