//
//  ScriptStrip.swift
//  Cue Studio
//

import Foundation

/// What the state strip on the script page says: the "Ready to record" switch (a draft or ready script) or RECORDED, and "Changed since
/// the last take" beside RECORDED once the words have moved on from the newest take; and whether the tools row offers "✦ Shape" (no cues yet).
/// No line of details beside the switch (owner, 31/10/2026: "Draft · Your script · No cues" cut "Ready to record" short, and said
/// what the switch, the words and the Cues pill already say). Leaving the page never changes the state: only the switch does (and
/// recording). Pure, so every state is tested.
nonisolated struct ScriptStrip: Equatable, Sendable {
    let state: ScriptState
    let cueCount: Int
    /// The words changed after the newest take was recorded.
    let isChangedSinceLastTake: Bool
    /// The words were edited this visit (a recorded script has moved on from its take).
    let isEdited: Bool
    /// The tools row offers "✦ Shape": there are words, and no cues yet but a disclosure's. Shape is rules, so it is there without
    /// Apple Intelligence too.
    let canShape: Bool
    /// It is being recorded in parts and its takes stopped before its end: the button goes on from there (`TakeParts.next`).
    let hasPartsLeft: Bool

    init(script: Script, takes: [Take], isEdited: Bool, hasPartsLeft: Bool = false) {
        state = script.state(takeCount: takes.count)
        cueCount = CueParser.count(in: script.text)
        let latest = takes.max { $0.number < $1.number }
        // Editing a recorded script moves it on from its take even before the new version is saved.
        let changed = script.changedSince(latestTakeVersion: latest?.scriptVersion) || (isEdited && !takes.isEmpty)
        isChangedSinceLastTake = changed && latest != nil
        self.isEdited = isEdited
        self.hasPartsLeft = hasPartsLeft && !takes.isEmpty
        canShape = ScriptCueShaper.cueCount(in: script.text) == 0 && !script.isEmpty
    }

    /// The one thing the strip says in words, in yellow beside RECORDED: "Changed since the last take", when the script has moved on
    /// from its newest take (what was recorded is no longer what is written). No take number: one take, many, or a video in parts, the
    /// newest take is the last one recorded, and a number says nothing about which part it is (ux-situacoes rule 6). Nil otherwise: the
    /// switch says draft or ready by itself.
    var signal: String? {
        guard state == .recorded, isChangedSinceLastTake else { return nil }
        return String(localized: "Changed since the last take")
    }

    /// A draft or ready script has the "Ready to record" switch; a recorded one says RECORDED (recording moved it there).
    var showsReadySwitch: Bool { state != .recorded }

    /// The switch is on.
    var isReady: Bool { state == .ready }

    /// Retake once there is a take; Record before.
    var recordsAgain: Bool { state == .recorded }
}
