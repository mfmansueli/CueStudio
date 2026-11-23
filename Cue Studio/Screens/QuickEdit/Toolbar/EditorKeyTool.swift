//
//  EditorKeyTool.swift
//  Cue Studio
//

import Foundation

/// The bar's tools a hardware keyboard reaches (`QuickEditViewModel+Keyboard`): Split ⌘B, Duplicate ⌘D, Delete ⌫, found on whatever bar is
/// up by what they do.
enum EditorKeyTool: CaseIterable {
    case split, duplicate, delete

    func matches(_ item: EditorToolbarItem) -> Bool {
        switch self {
        case .split:
            switch item.action {
            case .splitClip, .splitCaption, .splitMedia: true
            default: false
            }
        case .duplicate:
            switch item.action {
            case .duplicateClip, .duplicateText, .duplicateMedia: true
            default: false
            }
        case .delete:
            item.isPinned
        }
    }
}
