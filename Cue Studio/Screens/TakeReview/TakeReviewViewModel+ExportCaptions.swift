//
//  TakeReviewViewModel+ExportCaptions.swift
//  Cue Studio
//

import Foundation

/// Captions burnt in at export on a take never captioned: heard now, in every recording its edit plays.
extension TakeReviewViewModel {
    /// Captions to burn in come from the edit; a take never captioned gets them now from its voice, and from the voice of every
    /// other recording its edit plays (a video recorded in parts), as the editor makes them (`CaptionsHeard`); cached as source
    /// data. When none can be made, the video exports without them and `captionNotice` says why (the take's own reason): nothing is
    /// ever spread over the take in their place.
    func editForExport(_ take: Take) async -> TakeEdit? {
        captionNotice = nil
        let (base, needsCaptions) = baseEditForExport(take, edit: take.edit, burnsInCaptions: burnsInCaptions)
        guard needsCaptions, var edit = base else { return base }
        let recordings = captionRecordings(of: take, edit: edit)
        var outcomes: [(source: UUID?, outcome: CaptionOutcome)] = []
        for recording in recordings where !Task.isCancelled {
            guard let outcome = try? await editing.captions(
                forVideoAt: recording.url, script: recording.script, language: recording.language, spokenAmong: recording.candidates,
                progress: { _ in }
            ) else { continue }
            outcomes.append((recording.source, outcome))
        }
        let heard = CaptionsHeard(outcomes)
        guard heard.lines.isEmpty else {
            // A take played alone keeps the other transcripts it had; one in parts has each part's.
            let others = recordings.count > 1 ? heard.others : nil
            edit.captions = heard.lines
            edit.captionTranscript = heard.takeTranscript
            if let others { edit.sourceTranscripts = others }
            takes.cacheCaptions(heard.lines, transcript: heard.takeTranscript, others: others, for: take.id)
            return edit
        }
        switch outcomes.first(where: { $0.source == nil })?.outcome {
        case .captions?: break
        case .unavailable(let reason)?: captionNotice = reason.captionMessage
        case .noSpeech?, .noAudio?: captionNotice = String(localized: "No speech to caption, so the video has none.")
        case nil: captionNotice = String(localized: "Couldn’t listen to this take, so the video has no captions.")
        }
        return edit
    }

    /// What captions at export listen to: the take, with its script, then each other recording its edit plays, with its own (as the
    /// editor does, `CaptionsViewModel.makeCaptions`). On Auto, one without a script is heard in the language it's spoken in.
    private func captionRecordings(of take: Take, edit: TakeEdit) -> [CaptionRecording] {
        func recording(_ source: UUID?, url: URL, script: Script?) -> CaptionRecording {
            CaptionRecording(
                source: source, url: url, script: script?.text ?? "",
                language: edit.captionLanguage.map(SpeechLanguageRequest.language) ?? speechLanguageFor(script),
                candidates: edit.captionLanguage == nil ? likelySpokenLanguagesFor(script) : []
            )
        }
        let own = recording(nil, url: takes.videoURL(for: take), script: take.captionScript(current: library.script(id: take.scriptID)))
        let others = edit.sources.filter { source in edit.timeline.segments.contains { $0.sourceID == source.id } }.map { source in
            recording(source.id, url: EditMediaFiles.url(for: source.fileName), script: source.script(takes: takes, library: library))
        }
        return [own] + others
    }
}
