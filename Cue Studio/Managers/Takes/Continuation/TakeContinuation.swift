//
//  TakeContinuation.swift
//  Cue Studio
//

import Foundation

/// The switches of recording a script in parts (the owner's request of 16 and 17/12/2026): the next take goes on where the last one stopped,
/// and the parts make one video in the script's order (`TakeParts`).
nonisolated enum TakeContinuation {
    /// Off, every take starts at the top and is a video's one take or one of its versions, as it always was (takes still note what they read
    /// and their video, for the day it is back on). `-uiTestNoTakeContinuation` turns it off in Debug.
    static var isEnabled: Bool {
        #if DEBUG
        !CommandLine.arguments.contains("-uiTestNoTakeContinuation")
        #else
        true
        #endif
    }

    /// The owner's three choices, each in this one place.
    ///
    /// Back (‹) from a take's review goes on from where the takes stopped; false: it goes to the top, and only the script page goes on.
    static let backContinues = true
    /// A take that stopped inside a sentence goes on from that sentence's start; false: from the very word it stopped at.
    static let goesBackToTheSentence = true
    /// "Pick your best take" opens by itself only while the takes are whole runs to choose from; false: after every second take, parts too.
    static let pickWaitsForWholeTakes = true
}
