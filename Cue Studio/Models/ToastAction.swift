//
//  ToastAction.swift
//  Cue Studio
//

import Foundation

/// The one button a toast can carry ("Undo"): shown beside the message for as long as the toast
/// stays, and the toast goes with a tap on it.
struct ToastAction {
    let title: String
    /// The button may go under the message at any text size, where the message doesn't fit two lines beside it: for a long button ("Delete 2
    /// other takes · 480 MB") or a long message. The others stay a row at the default size (`ToastView`).
    var mayGoUnder = false
    let perform: @MainActor () -> Void
}
