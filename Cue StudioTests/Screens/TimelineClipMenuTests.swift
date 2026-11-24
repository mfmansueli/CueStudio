//
//  TimelineClipMenuTests.swift
//  Cue StudioTests
//

import Testing
import UIKit
@testable import Cue_Studio

/// A right-click on a timeline clip (a Mac, an iPad's pointer; `TimelineClipMenu`): a secondary click, never a plain click, a finger's tap or
/// the Reorder hold, and a menu with the clip bar's Split, Duplicate and Delete.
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
        let menu = TimelineClipMenu(on: view, onMac: false, pickClip: { _ in nil }, perform: { _, _ in })
        let click = try #require(view.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
        #expect(click.buttonMaskRequired == .secondary)
        #expect(view.interactions.contains { $0 is UIEditMenuInteraction })
        withExtendedLifetime(menu) {}
    }

    /// On a Mac, the system's context menu (a right-click or Control-click only): no tap recognizer, which took the Mac's plain clicks too.
    @Test func aMacUsesTheContextMenu() throws {
        let view = UIView()
        let clip = UUID()
        let menu = TimelineClipMenu(on: view, onMac: true, pickClip: { $0.x > 10 ? clip : nil }, perform: { _, _ in })
        // The context menu brings its own recognizers; none is the tap that took plain clicks.
        #expect(!(view.gestureRecognizers ?? []).contains { ($0 as? UITapGestureRecognizer)?.buttonMaskRequired == .secondary })
        let interaction = try #require(view.interactions.compactMap { $0 as? UIContextMenuInteraction }.first)
        #expect(!view.interactions.contains { $0 is UIEditMenuInteraction })
        #expect(menu.contextMenuInteraction(interaction, configurationForMenuAtLocation: CGPoint(x: 20, y: 0)) != nil)
        #expect(menu.contextMenuInteraction(interaction, configurationForMenuAtLocation: CGPoint(x: 5, y: 0)) == nil)
    }
}
