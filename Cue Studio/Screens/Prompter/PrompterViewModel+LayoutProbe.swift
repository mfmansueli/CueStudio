//
//  PrompterViewModel+LayoutProbe.swift
//  Cue Studio
//

import Foundation

#if DEBUG
extension PrompterViewModel {
    /// `-uiTestLayoutProbe` (LaunchOptions): only the test that reads it pays for it, as the text redraws every scrolled frame.
    static let showsLayoutProbe = ProcessInfo.processInfo.arguments.contains("-uiTestLayoutProbe")

    /// For the UI tests (`prompter.layoutProbe`): where the text's first paragraph is measured, the word on the guide, and where the
    /// first word would be put on it (0: the guide, from the text's own top).
    var layoutProbe: String {
        let top = paragraphFrames.first.map { String(format: "%.1f", $0.lowerBound) } ?? "none"
        let first = currentWords()?.offset(forWord: 0, paragraphFrames: paragraphFrames, lineHeight: lineHeight, endOffset: engine.endOffset)
        return "top \(top); guide \(wordOnTheGuide().map(String.init) ?? "none"); first word at \(first.map { String(format: "%.1f", $0) } ?? "none")"
    }
}
#endif
