//
//  ExportOutputChoice.swift
//  Cue Studio
//

import Foundation

/// What one export burns into the file besides the edit (D11): whether its captions go in, and in which language. It starts from the
/// editor (`editorDefault(of:)`: the captions the edit shows, in the language it shows them, a translation included), and an output option
/// never changes the saved edit: a choice that differs from the editor applies to the exports of that version only, and says so
/// (`difference(from:)`).
nonisolated struct ExportOutputChoice: Equatable, Sendable {
    var burnsInCaptions: Bool
    var captionDisplay: CaptionDisplay

    /// The editor's own: the edit's captions shown or hidden, in its caption language. A never-edited take has none, and neither has an
    /// edit whose lines were all deleted (Delete all, or each line's Delete, leaves it "shown" with no lines, its switch reading off):
    /// burning that in would hear the take again and put back the very captions the creator deleted. Captions picked in Export options
    /// for such a video are still made at export (`pickedOutput`).
    static func editorDefault(of edit: TakeEdit?) -> ExportOutputChoice {
        let shows = (edit?.showsCaptions ?? false) && !(edit?.captions.isEmpty ?? true)
        return ExportOutputChoice(burnsInCaptions: shows, captionDisplay: edit?.captionDisplay ?? .original)
    }

    /// How this choice differs from what the editor shows, for the line that says so; nil when it is the editor's.
    func difference(from editor: ExportOutputChoice) -> Difference? {
        if burnsInCaptions != editor.burnsInCaptions { return burnsInCaptions ? .addsCaptions : .removesCaptions }
        if burnsInCaptions, captionDisplay != editor.captionDisplay { return .otherLanguage }
        return nil
    }

    /// What only the export changes.
    enum Difference: Equatable, Sendable {
        /// Captions in the video although the editor hides them.
        case addsCaptions
        /// No captions in the video although the editor shows them.
        case removesCaptions
        /// The captions in another language (or both) than the editor's.
        case otherLanguage

        var text: String {
            switch self {
            case .addsCaptions: String(localized: "Captions in this export only · your edit stays as it is")
            case .removesCaptions: String(localized: "No captions in this export · your edit keeps them")
            case .otherLanguage: String(localized: "Caption language for this export only · your edit keeps its own")
            }
        }
    }
}
