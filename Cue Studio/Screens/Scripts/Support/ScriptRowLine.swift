//
//  ScriptRowLine.swift
//  Cue Studio
//

import Foundation

/// The mono line under a script's title (v29), in capitals: "TIKTOK" for a script that is ready (the owner took its length, cues and
/// topic off the list, 30/10/2026), "SHORTS · 2H AGO" for a draft, "TIKTOK · 3 TAKES · READY" once there are takes (the video's own
/// stage, the same `TakeStage` the Takes tab shows), "TIKTOK · 3 PARTS · IN EDIT" when its newest video is recorded in parts.
nonisolated struct ScriptRowLine: Equatable, Sendable {
    let values: [String]

    /// - Parameter finish: how a finished video went out, asked only of one: "SAVED" when it was only saved.
    init(
        script: Script, state: ScriptState, takes: [Take], hasDraft: (UUID) -> Bool, finish: ([Take]) -> TakeFinish? = { _ in nil }
    ) {
        var values = [script.platform.label]
        switch state {
        case .ready:
            break
        case .draft:
            values.append(script.isEmpty ? String(localized: "Blank") : Self.ago(script.updatedAt))
        case .recorded:
            // A video recorded in parts says what Takes says of it: "3 PARTS · IN EDIT", pieces of one video, not takes to pick from.
            let newest = takes.max { $0.recordedAt < $1.recordedAt }
            let video = newest.map { $0.videoKey.takes(in: takes) } ?? []
            // One part so far (`TakeParts.lonePart`) says "1 PART · IN EDIT", as Takes does, never "1 TAKE · READY".
            let found = TakeParts(video: video, script: script).flatMap { $0.isInParts ? $0 : nil }
            if let parts = found ?? TakeParts.lonePart(video: video, script: script) {
                values.append(String(localized: "\(parts.parts.count) parts"))
                values.append(TakeStage(takes: video, hasDraft: hasDraft, parts: parts.parts.map(\.take.id)).pipelineLabel(finish: finish(video)))
            } else {
                values.append(takes.count == 1 ? String(localized: "1 take") : String(localized: "\(takes.count) takes"))
                values.append(TakeStage(takes: takes, hasDraft: hasDraft).pipelineLabel(finish: finish(takes)))
            }
        }
        self.values = values
    }

    /// "2h ago", "yesterday", in the interface's language.
    /// The short form, unless the language writes it as a signed number (French "-5 h", Swedish "−5 h", Norwegian "-5 t"),
    /// which reads as a minus: then the abbreviated one ("il y a 5 h").
    static func ago(_ date: Date, locale: Locale = .interface) -> String {
        var style = Date.RelativeFormatStyle(presentation: .named, unitsStyle: .narrow)
        style.locale = locale
        let short = date.formatted(style)
        guard let first = short.unicodeScalars.first, signs.contains(first) else { return short }
        style.unitsStyle = .abbreviated
        return date.formatted(style)
    }

    private static let signs = CharacterSet(charactersIn: "-+\u{2212}")
}
