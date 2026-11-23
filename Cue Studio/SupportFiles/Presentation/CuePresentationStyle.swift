//
//  CuePresentationStyle.swift
//  Cue Studio
//

import SwiftUI

/// How `CuePresentation` and `CueItemPresentation` present: SwiftUI's sheet, full-screen cover or popover.
enum CuePresentationStyle {
    case sheet
    case fullScreenCover
    case popover(attachmentAnchor: PopoverAttachmentAnchor, arrowEdge: Edge?)
}
