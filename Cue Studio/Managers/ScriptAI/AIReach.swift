//
//  AIReach.swift
//  Cue Studio
//

import Foundation

/// What Cue's AI can do here, for the places that once asked only whether Apple Intelligence runs (DESIGN_PROJECT §57: with Ultra AI chosen,
/// Apple Intelligence's availability doesn't matter). Three questions, each with its own answer:
/// - **writing** an idea (the Logbook's ✦ Write, the sponsored ad, "+" › Let Cue draft it): Ultra AI when it is the writer, or that place's
///   own Apple Intelligence check;
/// - **the voice's "needs Apple Intelligence" box**: only when nothing can use the voice, not even the Ultra AI invitation showing beside it;
/// - **the voice at work** (✦ Preview, the next question on the Profile's card, the voice-question tips): Apple Intelligence, or Ultra AI
///   allowed (every Ultra AI script carries the voice).
///
/// An answered comment and Import my writing stay Apple Intelligence's (§57), and the paywall keeps its own `aiIsAvailable`.
nonisolated struct AIReach: Equatable, Sendable {
    /// Apple Intelligence runs here (`AIStatus.isAvailable`).
    let apple: Bool
    /// Ultra AI is offered and the creator allowed it (`UltraScriptService.isReady`).
    let ultraReady: Bool
    /// Ultra AI's invitation is due (`UltraScriptService.showsInvite`).
    let ultraInvites: Bool
    /// The dock's chip picked Ultra AI and it is allowed (`ScriptStarter.writesWithUltra`).
    let writesWithUltra: Bool

    init(apple: Bool, ultraReady: Bool = false, ultraInvites: Bool = false, writesWithUltra: Bool = false) {
        self.apple = apple
        self.ultraReady = ultraReady
        self.ultraInvites = ultraInvites
        self.writesWithUltra = writesWithUltra
    }

    /// An idea sent from a place whose Apple Intelligence check says `appleCan` gets written (not opened as a blank draft).
    func writes(appleCan: Bool) -> Bool { writesWithUltra || appleCan }

    /// The voice is put to work: its preview, its next question and its tips are worth showing.
    var usesVoice: Bool { apple || ultraReady }

    /// Nothing can use the voice, and no Ultra AI invitation is there to offer something that can: the page says it needs Apple Intelligence.
    var voiceNeedsApple: Bool { !apple && !ultraReady && !ultraInvites }
}

extension AIReach {
    /// As the app's services say it now.
    @MainActor
    init(aiStatus: AIStatus, ultra: UltraScriptService, starter: ScriptStarter) {
        self.init(
            apple: aiStatus.isAvailable, ultraReady: ultra.isReady, ultraInvites: ultra.showsInvite, writesWithUltra: starter.writesWithUltra
        )
    }
}
