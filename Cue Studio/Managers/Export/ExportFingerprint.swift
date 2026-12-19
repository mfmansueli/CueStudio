//
//  ExportFingerprint.swift
//  Cue Studio
//

import CryptoKit
import Foundation

/// A stable name for "this take, this edit, these export settings": an exported file is reused for a retry only while
/// the fingerprint is the same, so changing anything (a trim, the captions, the quality, the recording) never brings back
/// stale output. `Hashable.hashValue` can't do this job: it is different on every launch. It is also what counts as the same video for
/// the free exports; what the file was drawn with beyond the edit (fonts, media files, Cue's build) is `ExportRenderStamp`, checked
/// before a file is reused.
nonisolated enum ExportFingerprint {
    static func make(takeID: UUID, source: URL, options: ExportOptions) -> String {
        var parts: [String] = [
            takeID.uuidString,
            options.aspect.rawValue,
            "captions:\(options.burnsInCaptions)",
            "short:\(options.shortSide.map { String(Double($0)) } ?? "-")",
            "fps:\(options.frameRate.map { String($0) } ?? "-")",
            sourceStamp(of: source),
        ]
        if let edit = options.edit, !leavesTheRecordingAsItWas(edit, burnsInCaptions: options.burnsInCaptions) {
            // An edit that can't be written as text is never the same as another one: nothing is reused, and nothing is taken as
            // already counted.
            parts.append(text(of: edit) ?? "unreadable-\(UUID().uuidString)")
        } else {
            parts.append("no-edit")
        }
        let digest = SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// What a take never edited keeps once captions were heard for it (`TakeLibraryService.cacheCaptions`: the lines and their transcript as
    /// source data, their safe margins, the voice as recorded), exported without them: nothing in the file changes, so it is the recording as
    /// it was, the same video as no edit at all. Anything else in the edit (a trim, a look, the voice enhanced), or captions shown or burned
    /// in, is a video of its own.
    private static func leavesTheRecordingAsItWas(_ edit: TakeEdit, burnsInCaptions: Bool) -> Bool {
        let timeline = edit.timeline
        // The whole recording in one untouched piece, whatever the piece's own identity.
        guard !burnsInCaptions, !edit.showsCaptions, timeline.segments.count == 1, timeline.otherSources.isEmpty, !timeline.isArranged,
              timeline.segments[0] == EditSegment(id: timeline.segments[0].id, sourceStart: 0, sourceEnd: edit.sourceDuration) else { return false }
        var untouched = TakeEdit(sourceDuration: edit.sourceDuration, aspect: edit.aspect)
        untouched.timeline = timeline
        untouched.voiceEnhancement = .off
        untouched.enhancesVoice = false
        if let margins = edit.captionCollection?.safeMargins { untouched.captionCollection?.safeMargins = margins }
        untouched.captions = edit.captions
        untouched.captionTranscript = edit.captionTranscript
        untouched.captionsHeardIn = edit.captionsHeardIn
        untouched.setAsideTranscripts = edit.setAsideTranscripts
        untouched.partsSeen = edit.partsSeen
        return untouched == edit
    }

    /// The lists that are sets in the edit (`TakeEdit.lockedLayers`, Auto edit's steps, a cover's elements and highlighted words), written in
    /// whatever order the set is in, which changes from one launch to the next (Swift seeds its hashing per launch).
    private static let unorderedKeys: Set<String> = ["lockedLayers", "ranSteps", "offSteps", "elements", "highlights"]
    /// A dictionary keyed by `UUID` (`EditTimeline.otherSources`), written as key, value, key, value in its own order.
    private static let unorderedPairKeys: Set<String> = ["otherSources"]

    /// The edit as text, the same on every launch: its sets and its dictionary keyed by `UUID` put in order (each written in the order
    /// it happened to be in, a video exported yesterday would count as another one today), the keys sorted.
    static func text(of edit: TakeEdit) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        // Which takes of a video in parts the editor offered, and which cuts it made by itself, aren't in the file; nor is what it keeps to
        // hear captions again (the language each recording's lines were heard in, what was heard in another language), which 1.0.4 began
        // writing: with it, every video exported before would be another one, and sharing it again would cost another free export.
        var edit = edit
        edit.partsSeen = nil
        edit.captionsHeardIn = nil
        edit.setAsideTranscripts = []
        for index in edit.suggestions.indices { edit.suggestions[index].cutWhenOpened = nil }
        guard let data = try? encoder.encode(edit), var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        // An empty list is still written, where an edit saved before had nothing.
        object["setAsideTranscripts"] = nil
        guard let text = try? JSONSerialization.data(withJSONObject: inOrder(object, key: nil), options: [.sortedKeys]) else { return nil }
        return String(bytes: text, encoding: .utf8)
    }

    private static func inOrder(_ value: Any, key: String?) -> Any {
        if let object = value as? [String: Any] {
            return object.reduce(into: [String: Any]()) { $0[$1.key] = inOrder($1.value, key: $1.key) }
        }
        guard let list = value as? [Any] else { return value }
        let items = list.map { inOrder($0, key: nil) }
        if let key, unorderedKeys.contains(key) {
            return items.sorted { "\($0)" < "\($1)" }
        }
        if let key, unorderedPairKeys.contains(key), items.count.isMultiple(of: 2) {
            let pairs = stride(from: 0, to: items.count, by: 2).map { (items[$0], items[$0 + 1]) }
            return pairs.sorted { "\($0.0)" < "\($1.0)" }.flatMap { [$0.0, $0.1] }
        }
        return items
    }

    /// The recording's size and modification time: a different file under the same name is a different export. (Read with
    /// `FileManager`: `URL.resourceValues` caches what it read.)
    private static func sourceStamp(of url: URL) -> String {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.intValue ?? -1
        let modified = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size)@\(Int(modified))"
    }
}
