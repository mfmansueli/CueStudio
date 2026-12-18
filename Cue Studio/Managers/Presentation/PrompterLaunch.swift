//
//  PrompterLaunch.swift
//  Cue Studio
//

import Foundation

/// Opens the prompter full screen. A nil script records freestyle.
struct PrompterLaunch: Identifiable, Hashable {
    let id = UUID()
    var scriptID: UUID?
    var mode: PrompterMode
    /// The network the recorder opens on when it was asked for one (a Retake of a video recorded for Reels records for Reels); nil: the
    /// script's, or the creator's default in Freestyle.
    var platform: Platform?
    /// The whole script again (Retake on a video in Takes), instead of where its takes stopped (`TakeParts.next`).
    var startsAtTheTop = false
    /// The video the takes go in, and the part still to record the text opens at (`PresentationService.recordPart`); nil: the script's
    /// current video, where its takes stopped.
    var video: UUID?
    var part: ScriptPlace?
    /// When set, the prompter opens on this take's review instead of the camera.
    var reviewTakeID: UUID?
    /// The first flight's practice run: the prompter over the front camera, not recording.
    var isPractice = false
    /// What the review does as it opens: the Takes tab's swipe and peek go straight to Share or Edit.
    var reviewAction: ReviewLaunchAction?
    /// The take being edited, when the recorder opens over its editor for one more clip (`PrompterViewModel+ForEdit`).
    var editedTakeID: UUID?
}
