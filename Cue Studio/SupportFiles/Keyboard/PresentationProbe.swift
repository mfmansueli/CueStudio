//
//  PresentationProbe.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// An empty view that tells whether the screen it sits in is the one in front: nothing presented over it. A key on a sheet is still
/// reached while another sheet is up over it (UIKit passes keys from a presented screen to the one that presented it), so a key that
/// closes or changes a screen asks this first.
struct PresentationProbe: UIViewRepresentable {
    /// Holds the probe's view for whoever asks, without redrawing anything.
    final class Handle {
        fileprivate weak var view: UIView?

        /// The probe's view, when another view stands for it (`PriorityKeyAnchor`).
        func place(_ view: UIView) {
            self.view = view
        }

        /// No other screen is presented over the one holding the probe (one leaving doesn't count). True before the probe is placed.
        var isFrontmost: Bool {
            guard let view else { return true }
            var responder: UIResponder? = view
            while let current = responder, !(current is UIViewController) { responder = current.next }
            guard var controller = responder as? UIViewController else { return true }
            while let parent = controller.parent { controller = parent }
            guard let presented = controller.presentedViewController else { return true }
            return presented.isBeingDismissed
        }
    }

    let handle: Handle

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        handle.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        handle.view = view
    }
}
