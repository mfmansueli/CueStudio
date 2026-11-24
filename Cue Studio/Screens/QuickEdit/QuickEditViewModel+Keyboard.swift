//
//  QuickEditViewModel+Keyboard.swift
//  Cue Studio
//

import Foundation

/// The editor on a hardware keyboard (the iPad's Video menu, `CueCommands`): Space plays or pauses, ← → step a frame, ⌘B splits, ⌘D
/// duplicates and ⌫ deletes what is picked. Split, Duplicate and Delete are the picked item's own tools on the bar (or the clip's, with
/// nothing picked), tapped through `tap(_:)`, so a key does exactly what the button does and says why when it can't.
extension QuickEditViewModel {
    /// Keys without ⌘ reach the edit: the editor is the screen in front (no sheet, cover or question over it) and no panel with a text field
    /// is open (Space and ⌫ belong to the words there). A panel shown as a sheet beside the video keeps the keys: the video is still in reach.
    var acceptsEditorKeys: Bool {
        acceptsSpaceToPlay && !holdsPresentation && !audio.isRecordingVoiceOver
    }

    /// Something of the editor's is up over it: a sheet of its own, Cover Studio, a question.
    private var holdsPresentation: Bool {
        session.partChoice != nil || brand.kitToApply != nil || brand.kitBeingEdited != nil || templateTrial != nil
            || captions.showsTranslation || look.showsPasteLook || cover.coverStudio != nil || captions.confirmsDeletingAll
            || captions.confirmsCaptionReplacement || showsBlurCheck || overlays.soundChoiceMediaID != nil
    }

    /// The bar's Split, Duplicate or Delete now, if it has one.
    func keyTool(_ tool: EditorKeyTool) -> EditorToolbarItem? {
        toolbarItems.first { tool.matches($0) }
    }

    /// ⌘B, ⌘D or ⌫: the bar's own tool, as if tapped.
    func performKeyTool(_ tool: EditorKeyTool) {
        guard acceptsEditorKeys, let item = keyTool(tool) else { return }
        tap(item)
    }
}
