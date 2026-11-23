//
//  WindowSize.swift
//  Cue Studio
//

import Observation
import SwiftUI

/// The size of Cue's window, measured at the root (`MeasuresWindow`) and kept up to date as it changes: an iPad in Split View or Stage Manager,
/// a window on the Mac. On an iPhone and on an iPad in full screen it is the screen's size. Nil until the root has been laid out.
@MainActor
@Observable
final class WindowSize {
    static let shared = WindowSize()

    private(set) var size: CGSize?

    private init() {}

    func update(_ size: CGSize) {
        guard size.width > 0, size.height > 0, size != self.size else { return }
        self.size = size
    }
}
