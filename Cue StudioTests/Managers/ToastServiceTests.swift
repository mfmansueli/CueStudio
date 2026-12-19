//
//  ToastServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Short confirmations: one at a time, each with its kind; one with a button ("Undo") stays long enough to reach it, and work
/// under way ends in the same pill as what came of it.
@MainActor
@Suite("Toasts")
struct ToastServiceTests {
    @Test func aToastWithAButtonStaysFourSecondsUnlessToldOtherwise() {
        let toast = ToastService()
        toast.frontHostAppeared(editor: true)
        #expect(toast.duration(for: nil, hasAction: false) == .seconds(2))
        #expect(toast.duration(for: nil, hasAction: true) == .seconds(4))
        #expect(toast.duration(for: .seconds(1), hasAction: true) == .seconds(1))
    }

    /// With VoiceOver on, the creator hears the toast and then swipes to its button: one with a button stays at least 10 s.
    @Test func withVoiceOverAToastWithAButtonStaysLongEnoughToReachIt() {
        let toast = ToastService()
        toast.isVoiceOverRunning = { true }
        #expect(toast.duration(for: nil, hasAction: true) == .seconds(10))
        #expect(toast.duration(for: .seconds(1), hasAction: true) == .seconds(10))
        #expect(toast.duration(for: .seconds(12), hasAction: true) == .seconds(12))
        #expect(toast.duration(for: nil, hasAction: false) == .seconds(2.4), "a toast with nothing to reach keeps its time")
    }

    @Test func theButtonGoesWithItsMessage() {
        let toast = ToastService()
        var undone = 0
        toast.show("8 lines deleted", action: ToastAction(title: "Undo") { undone += 1 })
        #expect(toast.message == "8 lines deleted" && toast.action?.title == "Undo")
        toast.action?.perform()
        #expect(undone == 1)
        // A newer toast without a button never shows the old one's.
        toast.show("Saved")
        #expect(toast.message == "Saved" && toast.action == nil)
        toast.show("Line deleted", action: ToastAction(title: "Undo") {})
        toast.dismiss()
        #expect(toast.message == nil && toast.action == nil)
    }

    /// A pasted look's Change beside its Undo: shown only with a first button, and gone with the toast or a newer one.
    @Test func aSecondButtonComesOnlyBesideAFirst() {
        let toast = ToastService()
        var changed = 0
        toast.show("Look pasted · 3 parts", action: ToastAction(title: "Undo") {}, secondaryAction: ToastAction(title: "Change") { changed += 1 })
        #expect(toast.action?.title == "Undo" && toast.secondaryAction?.title == "Change")
        toast.secondaryAction?.perform()
        #expect(changed == 1)
        toast.show("Saved")
        #expect(toast.secondaryAction == nil)
        toast.show("Odd", secondaryAction: ToastAction(title: "Change") {})
        #expect(toast.action == nil && toast.secondaryAction == nil)
        toast.show("Look pasted · 1 part", action: ToastAction(title: "Undo") {}, secondaryAction: ToastAction(title: "Change") {})
        toast.dismiss()
        #expect(toast.secondaryAction == nil)
    }

    @Test func aToastSaysItsKindAndANewOneComesInItsOwnPill() {
        let toast = ToastService()
        toast.show("Duplicated")
        #expect(toast.kind == .done)
        let first = toast.pill
        toast.show("Move playhead onto the clip", kind: .problem)
        #expect(toast.kind == .problem && toast.pill != first)
        toast.show("Fitted to 1:00 to 1:30", kind: .cue, action: ToastAction(title: "Undo") {})
        #expect(toast.kind == .cue && toast.action != nil)
        toast.dismiss()
        #expect(toast.kind == .done && toast.message == nil)
    }

    @Test func workThatEndsTurnsItsPillIntoWhatCameOfIt() {
        let toast = ToastService()
        let work = toast.showWorking("Drafting the Reels version…")
        #expect(toast.kind == .working && toast.message == "Drafting the Reels version…" && toast.pill == work)
        // What came of it takes the ring's place: the same pill, a new icon and new words.
        toast.show("Reels version saved", kind: .cue, ending: work)
        #expect(toast.pill == work && toast.kind == .cue && toast.message == "Reels version saved")
        // Ending the work afterwards leaves its result alone.
        toast.endWorking(work)
        #expect(toast.message == "Reels version saved")
        // The toast after that is a new one.
        toast.show("Duplicated")
        #expect(toast.pill != work)
    }

    @Test func workThatEndsInSilenceLetsItsRingGoButNeverAnothersToast() {
        let toast = ToastService()
        let stopped = toast.showWorking("Importing…")
        toast.endWorking(stopped)
        #expect(toast.message == nil)
        // An older piece of work ending never takes a newer one's ring, nor a toast that came after.
        let old = toast.showWorking("Freezing the frame…")
        toast.dismiss()
        let current = toast.showWorking("Extracting the sound…")
        toast.endWorking(old)
        #expect(toast.message == "Extracting the sound…" && toast.pill == current)
        toast.show("Saved to Photos")
        toast.endWorking(old)
        #expect(toast.message == "Saved to Photos")
        // A second piece of work while one runs comes in its own pill.
        let first = toast.showWorking("Freezing the frame…")
        let second = toast.showWorking("Extracting the sound…")
        #expect(first != second)
    }

    /// A sheet that shows the toast itself takes it from the root while it is up, and never counts below none.
    @Test func aSheetWithItsOwnHostTakesTheToastWhileItIsUp() {
        let toast = ToastService()
        toast.frontHostAppeared()
        #expect(toast.frontHosts == 1)
        // A sheet is not the editor: a toast keeps the app's 2.4 s over it.
        #expect(toast.defaultDuration == .seconds(2.4))
        toast.frontHostDisappeared()
        toast.frontHostDisappeared()
        #expect(toast.frontHosts == 0)
    }

    /// The editor takes the toast from the root's and the recorder's hosts under its cover, so it is drawn once (it was drawn three
    /// times, two out of sight), and its 2 s last until its last host goes: closing Add media over the editor put the app's 2.4 s back.
    @Test func theEditorTakesTheToastAndKeepsItsTwoSecondsUntilItsLastHostGoes() {
        let toast = ToastService()
        #expect(toast.defaultDuration == .seconds(2.4))
        toast.frontHostAppeared(editor: true)
        toast.frontHostAppeared(editor: true)
        #expect(toast.frontHosts == 2 && toast.editorHosts == 2)
        // Add media closes, the editor stays.
        toast.frontHostDisappeared(editor: true)
        #expect(toast.frontHosts == 1 && toast.defaultDuration == .seconds(2))
        // The editor closes.
        toast.frontHostDisappeared(editor: true)
        #expect(toast.frontHosts == 0 && toast.defaultDuration == .seconds(2.4))
        toast.frontHostDisappeared(editor: true)
        #expect(toast.editorHosts == 0)
    }

    /// A working toast ends only with its own result: another operation's toast comes in its own pill, without the success tap's place.
    @Test func aToastFromAnotherOperationNeverEndsTheWork() {
        let toast = ToastService()
        let work = toast.showWorking("Freezing the frame…")
        toast.show("Duplicated")
        #expect(toast.pill != work && toast.kind == .done)
        let other = toast.showWorking("Extracting the sound…")
        toast.show("Sound extracted", ending: work)
        #expect(toast.pill != other, "An older work's result never takes a newer ring's place")
    }

    /// What came of work that took a while never takes the place of a toast with a button (its Undo may be the only way back): it waits for
    /// that toast to go, and only the newest waits.
    @Test func aResultWaitsForAToastWithAButton() {
        let toast = ToastService()
        var undone = false
        toast.show("Script deleted", action: ToastAction(title: "Undo") { undone = true })
        toast.showResult("Spanish version saved", kind: .cue)
        toast.showResult("Reels version saved", kind: .cue)
        #expect(toast.message == "Script deleted")
        toast.action?.perform()
        #expect(undone)
        toast.dismiss()
        #expect(toast.message == "Reels version saved" && toast.kind == .cue)
        // Without a button up, a result comes in at once.
        toast.showResult("Saved")
        #expect(toast.message == "Saved")
    }

    /// A button tapped takes its toast away, with what waited on it; one that puts up a toast of its own ("2 takes deleted" with Undo) leaves
    /// that one up: dismissed with the first, it would take the Undo, and the files it keeps, with it.
    @Test func aButtonThatSaysWhatItDidLeavesItsOwnToastUp() {
        let toast = ToastService()
        var left: [String] = []
        toast.show("Take deleted", action: ToastAction(title: "Undo") {})
        toast.onLeave(of: toast.pill) { left.append("first") }
        toast.perform(toast.action)
        #expect(toast.message == nil && left == ["first"])

        toast.show("Marked as best", action: ToastAction(title: "Delete") {
            toast.show("2 takes deleted", action: ToastAction(title: "Undo") {})
            toast.onLeave(of: toast.pill) { left.append("second") }
        })
        toast.perform(toast.action)
        #expect(toast.message == "2 takes deleted" && toast.action?.title == "Undo")
        #expect(left == ["first"], "what waits on the new toast still waits")
        toast.perform(toast.action)
        #expect(toast.message == nil && left == ["first", "second"])
    }

    /// Whoever waits on a toast hears when it leaves: its time, a dismiss, or another toast in its place; at once when it is already gone.
    @Test func leavingIsTold() {
        let toast = ToastService()
        var left: [String] = []
        toast.show("Take deleted", action: ToastAction(title: "Undo") {})
        toast.onLeave(of: toast.pill) { left.append("first") }
        toast.show("Duplicated")
        #expect(left == ["first"])
        toast.onLeave(of: toast.pill) { left.append("second") }
        toast.dismiss()
        #expect(left == ["first", "second"])
        toast.onLeave(of: UUID()) { left.append("gone") }
        #expect(left.last == "gone")
    }
}
