//
//  FrameMaskCaption.swift
//  Cue Studio
//

import SwiftUI

/// "16:9 · ONLY THE FRAME IS RECORDED": a quiet caption when the frame leaves part of the camera out (16:9, 1:1, 4:5), first in the stack over
/// the controls, where it always has room (the text window ends above that stack). Without it the dark bands of a YouTube frame read as a
/// fault (the owner, 09/11/2026). Only the preview: never recorded. 9 pt up to the largest standard text size; at the accessibility sizes it
/// grows as a caption does, up to the second (more than twice its size), on up to two lines.
struct FrameMaskCaption: View {
    let aspect: AspectRatio

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let size: CGFloat = 9

    var body: some View {
        let grows = dynamicTypeSize.isAccessibilitySize
        Text("\(aspect.label) · Only the frame is recorded")
            .font(grows ? .cue(Self.size, weight: .bold, for: min(dynamicTypeSize, .accessibility2)) : .fixed(Self.size, weight: .bold))
            .kerning(0.6)
            .textCase(.uppercase)
            .foregroundStyle(Palette.Camera.frameCaption)
            .shadow(color: Palette.textShadow, radius: 1.5, y: 1)
            .lineLimit(grows ? 2 : 1)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: grows)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .accessibilityIdentifier("prompter.frameCaption")
    }
}
