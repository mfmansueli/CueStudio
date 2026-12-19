//
//  PartsWords.swift
//  Cue Studio
//

import Foundation

/// What the editor says about a video recorded in parts, in one place: the words may still change after the owner's review.
enum PartsWords {
    /// The opening card while the parts are put together.
    static func puttingTogether(_ count: Int) -> String {
        String(localized: "Putting your \(count) parts in the script's order", comment: "Quick edit opening a video recorded in parts")
    }

    /// Parts whose recording couldn't be read as the editor opened.
    static func notFound(_ count: Int) -> String {
        String(localized: "\(count) parts couldn't be found. The others are in.", comment: "Quick edit: parts of the video whose file is gone")
    }

    static var cuttingPauses: String {
        String(localized: "Cutting long pauses…", comment: "Quick edit: working toast while long pauses are cut, after Before you edit")
    }

    static func pausesCut(_ count: Int) -> String {
        String(localized: "\(count) long pauses cut", comment: "Quick edit: toast with Undo after Cut long pauses")
    }

    static var noLongPauses: String {
        String(localized: "No long pauses to cut", comment: "Quick edit: Cut long pauses found none")
    }

    /// A room too noisy to tell pauses from speech.
    static var pausesUnreliable: String {
        String(localized: "Pauses can't be found reliably here", comment: "Before you edit and Quick edit: too much background sound to find pauses")
    }

    static var couldNotCleanUp: String {
        String(localized: "Couldn't clean up this time. Your video is as recorded.", comment: "Quick edit: Cut long pauses failed")
    }

    /// Parts that stopped inside a sentence the next part says again from its start: their half sentence was cut (`JoinRepeat`).
    static func repeatsCut(_ count: Int) -> String {
        String(
            localized: "\(count) repeated half sentences cut",
            comment: "Quick edit, with Undo: a part stopped in the middle of a sentence and the next part said that sentence again from its start, so the unfinished half was cut where the parts meet. The count is how many places."
        )
    }

    /// A part recorded after the video was put together went in at its place.
    static var newPartInOrder: String {
        String(localized: "New part added, in the script's order", comment: "Quick edit: a part recorded later went in where the script has it; with Undo")
    }

    /// The same, once the creator had reordered the clips.
    static var newPartAtTheEnd: String {
        String(localized: "New part added at the end", comment: "Quick edit: a part recorded later went in after the last clip; with Undo")
    }

    /// A part recorded again after the video was put together: the new take never goes in by itself, and this says where it is.
    static var recordedAgain: String {
        String(
            localized: "What you recorded again isn’t in the video yet · + › \(TimelineAddSource.takes.label)",
            comment: "Quick edit, as it opens: the creator recorded a part of the script again after putting the video together. The new take is not in the video; it is under the timeline's + button, then Your takes (the argument, as that menu says it)."
        )
    }

    /// The same, with a new part that did go in (the toast has Undo for it).
    static var newPartAndRecordedAgain: String {
        String(
            localized: "New part added. What you recorded again is in + › \(TimelineAddSource.takes.label)",
            comment: "Quick edit, as it opens, with Undo: a part never recorded before went into the video, and another part was recorded again: that new take did not go in and is under the timeline's + button, then Your takes (the argument, as that menu says it)."
        )
    }

    // MARK: - Before you edit

    static var beforeYouEdit: String {
        String(localized: "Before you edit", comment: "Title of the sheet that shows a video's parts before the editor opens")
    }

    /// "3 parts · 1:20 · in the script's order"
    static func summary(_ count: Int, length: TimeInterval) -> String {
        String(localized: "\(count) parts · \(DurationText.clock(length)) · in the script's order", comment: "Before you edit: parts ticked and the video's length")
    }

    static var nothingSelected: String {
        String(localized: "beforeYouEdit.nothingSelected", defaultValue: "Nothing selected", comment: "Before you edit: every part unticked")
    }

    /// "Take 4 · 0:31": its length, or how long its piece plays (`length`).
    static func take(_ take: Take, length: TimeInterval? = nil) -> String {
        String(localized: "Take \(take.number) · \(DurationText.clock(length ?? take.duration))", comment: "Before you edit: a take's number and length")
    }

    /// "3 takes", opening the part's takes.
    static func takes(_ count: Int) -> String {
        String(localized: "\(count) takes")
    }

    static var notRecorded: String {
        String(localized: "Not recorded", comment: "Before you edit: a part of the script with no take yet")
    }

    static var record: String {
        String(localized: "beforeYouEdit.record", defaultValue: "Record", comment: "Before you edit: records a part not recorded yet")
    }

    /// Under a part whose words were rewritten since its take: the row shows what the script says there now.
    static var scriptChanged: String {
        String(localized: "Script changed since this take", comment: "A part whose words were rewritten in the script after it was recorded")
    }

    static var notInYourVideo: String {
        String(localized: "Not in your video", comment: "A part or take left out of the video")
    }

    static var inYourVideo: String {
        String(localized: "In your video", comment: "The take that plays for its part")
    }

    /// Why a take stands for its part, only when Cue knows it.
    static func reason(_ reason: TryReason) -> String {
        switch reason {
        case .picked: String(localized: "Your pick", comment: "Before you edit: the creator starred this take")
        case .readToTheEnd: String(localized: "Reads the whole part", comment: "Before you edit: heard by Voice Following to the part's end")
        case .newest: String(localized: "beforeYouEdit.newest", defaultValue: "Newest", comment: "Before you edit: the take recorded last")
        }
    }

    /// Beside a take of a part that was heard stopping inside one of its sentences, before the part's end.
    static var stoppedMidSentence: String {
        String(
            localized: "Stopped mid-sentence",
            comment: "Before you edit, beside a take of a part (and in its preview): the recording stopped in the middle of a sentence, before the part's end. Short."
        )
    }

    // MARK: - Preview of a take

    /// The ▶︎ of a take in a part's list, for VoiceOver: "Watch Take 3" (Pick best's words).
    static func watch(_ take: Take) -> String {
        String(localized: "Watch \(take.label)")
    }

    /// The toast after the preview's trash (the review's words).
    static var takeDeleted: String {
        String(localized: "Take deleted")
    }

    /// The preview's main action: the take on screen plays for its part. No take number: the bar above names it.
    static var useThis: String {
        String(
            localized: "Use this",
            comment: "Button under a take that plays full screen, opened from a part's list of takes in Before you edit: this take goes in the video for that part. “This” is the take (a recording). Short: it sits beside “Next ›”."
        )
    }

    /// The preview goes on to the part's next take.
    static var next: String {
        String(localized: "Next")
    }

    /// The same for VoiceOver (the review's words).
    static var nextTake: String {
        String(localized: "Next take")
    }

    /// "2 of 3": which of the part's takes the preview shows.
    static func place(_ index: Int, of count: Int) -> String {
        String(localized: "\(index) of \(count)")
    }

    static var cutLongPauses: String {
        String(localized: "Cut long pauses", comment: "Before you edit: the switch that cuts long pauses when the editor opens")
    }

    static var keepsABreath: String {
        String(localized: "Keeps a natural breath", comment: "Before you edit: under Cut long pauses")
    }

    /// "Edit video · 3 parts", or "Edit video" with one or none.
    static func editVideo(_ count: Int) -> String {
        count > 1
            ? String(localized: "Edit video · \(count) parts", comment: "Takes, the Up next card (shown in capitals after “UP NEXT ·”) and the take review's main button: put a video recorded in parts together in the editor.")
            : String(localized: "Edit video", comment: "Button: opens a video recorded in parts to put its parts together in the editor. Short.")
    }

    /// The part's first words between the interface's quotation marks.
    static func quoted(_ opening: String) -> String {
        let locale = Locale.interface
        return (locale.quotationBeginDelimiter ?? "“") + opening + (locale.quotationEndDelimiter ?? "”")
    }
}
