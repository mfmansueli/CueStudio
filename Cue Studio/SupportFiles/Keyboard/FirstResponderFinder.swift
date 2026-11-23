//
//  FirstResponderFinder.swift
//  Cue Studio
//

import UIKit

/// The responder that has the keyboard, found the way UIKit allows: an action sent to no target reaches it first, and it says who it is.
enum FirstResponderFinder {
    private static weak var found: UIResponder?

    static func current() -> UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.cueReportFirstResponder), to: nil, from: nil, for: nil)
        return found
    }

    fileprivate static func report(_ responder: UIResponder) {
        found = responder
    }
}

extension UIResponder {
    @objc fileprivate func cueReportFirstResponder() {
        FirstResponderFinder.report(self)
    }
}
