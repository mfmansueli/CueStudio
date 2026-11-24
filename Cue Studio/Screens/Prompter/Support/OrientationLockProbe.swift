//
//  OrientationLockProbe.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// Locks the scene's orientation while `isLocked` (`InterfaceOrientationLock`), and lets it go when it turns false or the view leaves the
/// screen, whatever ended the take: Stop, the Remote, the watch, the script's end, an interruption, an error, or the recorder closing.
struct OrientationLockProbe: UIViewRepresentable {
    let isLocked: Bool

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.isLocked = isLocked
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.isLocked = isLocked
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.release()
    }

    final class ProbeView: UIView {
        var isLocked = false {
            didSet { apply() }
        }
        private weak var lockedWindow: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { release() } else { apply() }
        }

        private func apply() {
            guard let window else { return }
            if isLocked { lockedWindow = window }
            InterfaceOrientationLock.set(isLocked, in: window)
        }

        func release() {
            guard InterfaceOrientationLock.isLocked else { return }
            InterfaceOrientationLock.set(false, in: lockedWindow ?? window)
        }
    }
}
