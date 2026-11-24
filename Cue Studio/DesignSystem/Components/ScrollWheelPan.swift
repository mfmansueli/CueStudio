//
//  ScrollWheelPan.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// A trackpad's two-finger scroll or a mouse wheel, as a drag: each step's vertical movement, in points (up negative, as a finger moving
/// the content up), for a view that moves its own content with a `DragGesture` (which only fingers reach). Touches never start it, so it
/// never takes a finger's drag. The timeline's scroll-only pan, the same way (`TimelineScrollingView`).
struct ScrollWheelPan: UIGestureRecognizerRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.allowedScrollTypesMask = .all
        recognizer.allowedTouchTypes = []
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        let step = recognizer.translation(in: recognizer.view).y
        recognizer.setTranslation(.zero, in: recognizer.view)
        if step != 0 { onScroll(step) }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
