//
//  TextComposition.swift
//  Cue Studio
//

import UIKit

/// Text being composed with an input method (Japanese, Chinese, Korean…): the marked text the keyboard hasn't committed yet. Esc there
/// belongs to the composition (it cancels it), never to the sheet around the field.
enum TextComposition {
    /// Cancels the composition under way in the field that has the keyboard, if there is one: the marked text goes and nothing else
    /// changes. True when there was one (the key was the composition's).
    @discardableResult
    static func cancelIfComposing() -> Bool {
        guard let input = FirstResponderFinder.current() as? UITextInput, input.markedTextRange != nil else { return false }
        input.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
        input.unmarkText()
        return true
    }
}
