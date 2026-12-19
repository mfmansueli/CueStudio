//
//  EmptyStateLayoutTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The empty state keeps every line of its words whatever height it is offered, and Takes' empty search fits above the keyboard at the
/// largest text size: there, Takes' list gave the message one line once "Clear search" took two ("Essayez un autre…" in French,
/// "Probeer een ander…" in Dutch), and with both whole the button went under the keyboard (390 × 844 iPhone, 19/12/2026).
@MainActor
@Suite("EmptyState layout")
struct EmptyStateLayoutTests {
    /// Takes' list on a 390 pt iPhone: the screen less its margins (16 a side).
    private static let width: CGFloat = 358
    /// On that iPhone at the largest size, from under the network chips to the keyboard's suggestions: the search's empty state starts at
    /// 278.7 pt (its 8 pt above it), the keyboard at 526 (measured in the French capture, 19/12/2026).
    private static let roomAboveTheKeyboard: CGFloat = 526 - 278.7

    private func sized(_ view: some View, at type: DynamicTypeSize, language: String = "en") -> some View {
        view
            .environment(\.typeFollowsScreenWidth, false)
            .environment(\.dynamicTypeSize, type)
            .environment(\.locale, Locale(identifier: language))
            .environment(\._accessibilityReduceMotion, true)
    }

    private func height(of view: some View, offered: CGFloat = .infinity) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: Self.width, height: offered)).height
    }

    /// The words alone (the yellow button has its own smaller line when it has to): offered less than they need, still all of them.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3, .accessibility5])
    func itsWordsKeepTheirLinesInLessRoomThanTheyNeed(type: DynamicTypeSize) {
        let words = sized(EmptyState(icon: nil, title: "No matches", message: "Try another word."), at: type)
        let needed = height(of: words)
        #expect(height(of: words, offered: needed - 40) >= needed - 0.5, "\(type)")
    }

    /// Every language at the size the empty search stops growing at: "No matches", its line and Clear search, under the field and above
    /// the keyboard.
    @Test func theEmptySearchFitsAboveTheKeyboardInEveryLanguage() {
        let limit = TakesEmptyHalf.largestTypeAboveTheKeyboard
        for language in Bundle.main.localizations where language != "Base" {
            func shown(at type: DynamicTypeSize) -> CGFloat {
                let state = EmptyState(icon: nil, title: "No matches", message: "Try another word.", actionTitle: "Clear search")
                return height(of: sized(state, at: type, language: language))
            }
            let atLimit = shown(at: limit)
            #expect(
                atLimit <= Self.roomAboveTheKeyboard,
                "\(language): \(atLimit) pt; accessibility1 \(shown(at: .accessibility1)), accessibility2 \(shown(at: .accessibility2))"
            )
        }
    }

    /// The empty search at the largest size is the one at that limit: the words don't grow past it.
    @Test func theEmptySearchStopsGrowingAtItsLimit() {
        let search = TakesEmptyHalf(emptiness: .search, shelf: .toFinish, onRecord: {}, onShowAll: {})
        let largest = height(of: sized(search, at: .accessibility5, language: "fr"))
        let atLimit = height(of: sized(search, at: TakesEmptyHalf.largestTypeAboveTheKeyboard, language: "fr"))
        #expect(abs(largest - atLimit) < 0.5, "\(largest) pt at the largest size, \(atLimit) pt at the limit")
    }
}
