//
//  TopTabs.swift
//  Cue Studio
//

import Observation
import SwiftUI

/// Where the selected tab's content begins on an iPad, in the window's coordinates: under the tab bar the system puts at the top there
/// (`ReportsTopTabs`), so the root's toast comes in below the tabs instead of over them. Nil on an iPhone, whose tab bar is at the bottom.
@MainActor
@Observable
final class TopTabs {
    static let shared = TopTabs()

    private(set) var contentTop: CGFloat?

    private init() {}

    func report(_ top: CGFloat) {
        guard top != contentTop else { return }
        contentTop = top
    }
}
