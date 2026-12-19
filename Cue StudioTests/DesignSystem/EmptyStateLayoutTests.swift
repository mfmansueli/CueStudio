//
//  EmptyStateLayoutTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The empty state keeps every line of its words whatever height it is offered: at the largest text size Takes' list gave its empty
/// search less than it needed, and once "Clear search" took two lines the message kept one ("Essayez un autre…" in French, "Probeer
/// een ander…" in Dutch, on a 390 × 844 iPhone, 19/12/2026).
@MainActor
@Suite("EmptyState layout")
struct EmptyStateLayoutTests {
    /// Takes' list on a 390 pt iPhone: the screen less its margins (16 a side).
    private static let width: CGFloat = 358

    private func noMatches(at type: DynamicTypeSize) -> some View {
        EmptyState(icon: nil, title: "No matches", message: "Try another word.", actionTitle: "Clear search")
            .environment(\.typeFollowsScreenWidth, false)
            .environment(\.dynamicTypeSize, type)
            .environment(\._accessibilityReduceMotion, true)
    }

    private func height(of view: some View, offered: CGFloat) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: Self.width, height: offered)).height
    }

    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3, .accessibility5])
    func itsWordsKeepTheirLinesInLessRoomThanTheyNeed(type: DynamicTypeSize) {
        let needed = height(of: noMatches(at: type), offered: .infinity)
        #expect(height(of: noMatches(at: type), offered: needed - 40) >= needed - 0.5, "\(type)")
    }
}
