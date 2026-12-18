//
//  TakeEdit+Rehome.swift
//  Cue Studio
//

import Foundation

nonisolated extension TakeEdit {
    /// The same edit kept on another take of its video, once the take it was on is deleted (`TakeLibraryService.remove(_:keepingEditFor:)`):
    /// `heir`, the recording of the montage that inherits it (its `ClipSource.id`; nil when the edit doesn't play it yet), becomes the take
    /// itself, `heirDuration` long, and the deleted take's recording plays on as `formerTake` (its file linked into the edit's media). Every
    /// piece, caption, text, zoom, blur, background and cover frame stays on the recording it was on.
    func rehomed(heir: UUID?, heirDuration: TimeInterval, formerTake: ClipSource) -> TakeEdit {
        let former = formerTake.id
        func moved(_ id: UUID?) -> UUID? { id == nil ? former : (id == heir ? nil : id) }
        var edit = self
        // What was pinned to the take's own seconds is pinned to its pieces first: those seconds are the heir's from now on.
        if !edit.timeline.isArranged { edit.anchorOverlays() }
        let wasTreated = voiceReach.treats
        edit.timeline = edit.timeline.rehomed(heir: heir, heirDuration: heirDuration, formerTake: former)
        edit.sources = (sources.filter { $0.id != heir } + [formerTake]).map { source in
            var source = source
            let reversed = source.reversal?.sourceID, still = source.still?.sourceID
            source.reversal?.sourceID = moved(reversed)
            source.still?.sourceID = moved(still)
            return source
        }
        edit.voiceReach = .allRecordings(except: Set(edit.sources.map(\.id).filter { !wasTreated($0 == former ? nil : $0) }))
        edit.cleanUpAnalyzed = heir.map(cleanUpAnalyzedSources.contains) ?? false
        edit.cleanUpAnalyzedSources = cleanUpAnalyzedSources.filter { $0 != heir } + (cleanUpAnalyzed ? [former] : [])
        // What Clean up heard of the take (its words, its language) was the deleted take's.
        edit.cleanUpHearing = nil
        edit.moveRecordings(moved)
        return edit
    }

    /// Every mention of a recording (nil: the take) through `moved`.
    private mutating func moveRecordings(_ moved: (UUID?) -> UUID?) {
        for index in suggestions.indices { suggestions[index].sourceID = moved(suggestions[index].sourceID) }
        for index in pauseHearings.indices { pauseHearings[index].sourceID = moved(pauseHearings[index].sourceID) }
        for index in backgrounds.indices { backgrounds[index].sourceID = moved(backgrounds[index].sourceID) }
        for index in phraseZooms.indices { phraseZooms[index].sourceID = moved(phraseZooms[index].sourceID) }
        for index in captions.indices { captions[index].sourceID = moved(captions[index].sourceID) }
        for index in captionTranslations.indices {
            for line in captionTranslations[index].lines.indices {
                captionTranslations[index].lines[line].sourceID = moved(captionTranslations[index].lines[line].sourceID)
            }
        }
        let transcripts = ([captionTranscript].compactMap { $0 } + sourceTranscripts).map { transcript in
            var transcript = transcript
            transcript.sourceID = moved(transcript.sourceID)
            return transcript
        }
        captionTranscript = transcripts.first { $0.sourceID == nil }
        sourceTranscripts = transcripts.filter { $0.sourceID != nil }
        setAsideTranscripts = setAsideTranscripts.map { transcript in
            var transcript = transcript
            transcript.sourceID = moved(transcript.sourceID)
            return transcript
        }
        if let heard = captionsHeardIn {
            // The language each recording's lines were heard in goes with the recording.
            let languages: [(UUID?, String?)] = [(nil, heard.take)]
                + heard.sources.compactMap { key, code in UUID(uuidString: key).map { ($0, code) } }
            var moves = CaptionsHeardIn(take: nil, sources: [])
            for case let (id, code?) in languages {
                if let to = moved(id) { moves.sources[to.uuidString] = code } else { moves.take = code }
            }
            captionsHeardIn = moves
        }
        for index in texts.indices {
            let id = texts[index].clipAnchor?.sourceID
            texts[index].clipAnchor?.sourceID = moved(id)
        }
        for index in media.indices {
            let id = media[index].clipAnchor?.sourceID
            media[index].clipAnchor?.sourceID = moved(id)
        }
        for index in voiceOvers.indices {
            let id = voiceOvers[index].clipAnchor?.sourceID
            voiceOvers[index].clipAnchor?.sourceID = moved(id)
        }
        for index in splitScreen.framings.indices { splitScreen.framings[index].sourceID = moved(splitScreen.framings[index].sourceID) }
        for index in blurRegions.indices where !blurRegions[index].target.isMedia {
            blurRegions[index].target.recordingID = moved(blurRegions[index].target.recordingID)
        }
        if var frame = cover?.source.frame {
            frame.sourceID = moved(frame.sourceID)
            cover?.source = .clipFrame(frame)
        }
    }
}
