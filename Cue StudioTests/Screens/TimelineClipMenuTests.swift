//
//  TimelineClipMenuTests.swift
//  Cue StudioTests
//

import Testing
import UIKit
@testable import Cue_Studio

/// A right-click on a timeline clip (a Mac, an iPad's pointer; `TimelineClipMenu`): a secondary click, never a finger's tap or the
/// Reorder hold, and a menu with the clip bar's Split, Duplicate and Delete.
@MainActor
@Suite("Timeline clip menu")
struct TimelineClipMenuTests {
    @Test func theMenuHasTheClipBarsActions() {
        let menu = TimelineClipMenu(on: UIView(), pickClip: { _ in nil }, perform: { _, _ in }).menu(for: UUID())
        let actions = menu.children.compactMap { $0 as? UIAction }
        #expect(actions.map(\.title) == [EditorToolbarTool.split.label, EditorToolbarTool.duplicate.label, "Delete"])
        #expect(actions.last?.attributes.contains(.destructive) == true)
        #expect(actions.dropLast().allSatisfy { !$0.attributes.contains(.destructive) })
    }

    /// Only a secondary click opens it; the view keeps its own taps and holds, and gains the edit menu.
    @Test func onlyASecondaryClickOpensIt() throws {
        let view = UIView()
        let menu = TimelineClipMenu(on: view, pickClip: { _ in nil }, perform: { _, _ in })
        let click = try #require(view.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
        #expect(click.buttonMaskRequired == .secondary)
        #expect(view.interactions.contains { $0 is UIEditMenuInteraction })
        withExtendedLifetime(menu) {}
    }
}
