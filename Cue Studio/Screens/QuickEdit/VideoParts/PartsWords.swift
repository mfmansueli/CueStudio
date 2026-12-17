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
}
