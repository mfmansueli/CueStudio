//
//  SceneOrientationReader.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// Reports how the window's scene is turned and whether it fills the screen, as it changes: upright and upside down have the same size,
/// so the view's own geometry can't tell them apart. Selfie places the reading line by the lens with it (`FrontCameraPlacement`).
struct SceneOrientationReader: UIViewRepresentable {
    /// The interface's orientation, and whether the scene is as big as the screen (not a window beside another app).
    let onChange: (FrontCameraPlacement.Orientation, Bool) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: UIView {
        var onChange: ((FrontCameraPlacement.Orientation, Bool) -> Void)?
        private var observation: NSKeyValueObservation?
        private var reported: (FrontCameraPlacement.Orientation, Bool)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = nil
            guard let scene = window?.windowScene else { return }
            // KVO can fire on any thread: the handler is @Sendable and hops to the main actor.
            observation = scene.observe(\.effectiveGeometry, options: [.initial, .new]) { @Sendable [weak self] _, _ in
                Task { @MainActor in self?.report() }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        private func report() {
            guard let scene = window?.windowScene else { return }
            let geometry = scene.effectiveGeometry
            let orientation: FrontCameraPlacement.Orientation = switch geometry.interfaceOrientation {
            case .portraitUpsideDown: .portraitUpsideDown
            case .landscapeLeft: .landscapeLeft
            case .landscapeRight: .landscapeRight
            default: .portrait
            }
            let fillsScreen = geometry.coordinateSpace.bounds.size == scene.screen.bounds.size
            guard reported?.0 != orientation || reported?.1 != fillsScreen else { return }
            reported = (orientation, fillsScreen)
            onChange?(orientation, fillsScreen)
        }
    }
}
