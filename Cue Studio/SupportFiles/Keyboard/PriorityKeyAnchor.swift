//
//  PriorityKeyAnchor.swift
//  Cue Studio
//

import UIKit

/// The empty view of a `PriorityKey`: it gives its binding the window's root controller as it joins a window (every screen of the window,
/// sheets and covers too, reaches that controller's key commands), and nothing as it leaves.
final class PriorityKeyAnchor: UIView {
    weak var binding: PriorityKeyBinding?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        binding?.move(to: window?.rootViewController)
    }
}
