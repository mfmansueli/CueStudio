//
//  QuickEditCopyLookTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
import UIKit
@testable import Cue_Studio

/// Copy look and Paste look between clips: the copied clip's look as it plays (the take's with its own on top), only the parts
/// picked, on one clip or every clip, in one undo step; and the clip's tools that reach the whole video say so.
@MainActor
@Suite("Quick edit copy look")
struct QuickEditCopyLookTests {
    private func makeViewModel(cuts: [Double] = [10, 20]) async -> (QuickEditViewModel, FakeEditPlayback) {
        var take = TestData.take(scriptID: nil, number: 3)
        take.duration = 30
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: []))
        library.load()
        let editor = FakeTakeEditor()
        editor.duration = 30
        let player = FakeEditPlayback()
        let viewModel = QuickEditViewModel(
            take: takes.takes[0], takes: takes, library: library, editing: editor, drafts: FakeDraftStore(), toast: ToastService(),
            player: player, mediaImporter: FakeMediaImporter(), recorder: FakeVoiceRecorder(), styles: FakeTextStyleStore()
        )
        await viewModel.prepare()
        // Three clips: 0–10, 10–20, 20–30.
        for cut in cuts {
            var timeline = viewModel.edit.timeline
            timeline.split(atEdited: cut)
            viewModel.commit(timeline)
        }
        return (viewModel, player)
    }

    /// A clip's photo background copied, then undone, and the editor left with nothing to save: the photo the copied look names
    /// stays, so Paste look next time brings it back instead of a missing file.
    @Test func aCopiedLookKeepsItsBackgroundPhotoOnLeaving() async throws {
        let (viewModel, _) = await makeViewModel(cuts: [])
        let file = try EditMediaFiles.newFile(pathExtension: "jpg")
        try Data([0]).write(to: file.url)
        defer { EditMediaFiles.remove([file.name]) }
        let clip = try #require(viewModel.edit.timeline.segments.first).id
        viewModel.selection = .clip(clip)
        viewModel.look.setBackgroundImage(file.name, on: .clip(clip))
        viewModel.look.copyClipLook()
        viewModel.undo()
        #expect(viewModel.edit.copiedLook?.background?.imageFileName == file.name, "the copy stays; copying is no undo step")
        #expect(!viewModel.hasUnsavedChanges)
        #expect(viewModel.cancel())
        #expect(EditMediaFiles.exists(file.name))
    }

    @Test func onlyThePickedPartsGoOnThePickedClip() async throws {
        let (viewModel, _) = await makeViewModel()
        var first = viewModel.edit.timeline.segments[0]
        var look = ClipLook()
        look.exposure = 30
        look.filter = .film
        first.look = look
        first.zoom = .pushIn
        var timeline = viewModel.edit.timeline
        timeline.replaceSegment(first)
        viewModel.commit(timeline)

        viewModel.selection = .clip(first.id)
        viewModel.perform(.copyLook)
        #expect(viewModel.look.canPasteLook)
        let second = viewModel.edit.timeline.segments[1].id
        viewModel.selection = .clip(second)
        viewModel.perform(.pasteLook)
        #expect(viewModel.look.showsPasteLook)
        viewModel.look.togglePasteLookPart(.zoom)
        let steps = viewModel.document.history.past.count
        viewModel.look.pasteLook(on: false)
        let pasted = try #require(viewModel.edit.timeline.segment(id: second))
        #expect(pasted.look?.exposure == 30)
        #expect(pasted.look?.filter == .film)
        #expect(pasted.zoom == nil)
        #expect(viewModel.edit.timeline.segments[2].look == nil)
        #expect(viewModel.document.history.past.count == steps + 1)
        viewModel.undo()
        #expect(viewModel.edit.timeline.segment(id: second)?.look == nil)
    }

    @Test func everyClipTakesItAndTheTakesLookShowsThrough() async throws {
        let (viewModel, _) = await makeViewModel()
        // The take is warm; the first clip copies as warm even without its own.
        viewModel.changeEdit { $0.warmth = 40 }
        viewModel.selection = .clip(viewModel.edit.timeline.segments[0].id)
        viewModel.look.copyClipLook()
        viewModel.changeEdit { $0.warmth = 0 }
        // A clip with a look of its own loses it for the pasted parts.
        var third = viewModel.edit.timeline.segments[2]
        var own = ClipLook()
        own.warmth = -20
        third.look = own
        var timeline = viewModel.edit.timeline
        timeline.replaceSegment(third)
        viewModel.commit(timeline)
        viewModel.look.pasteLook(on: true)
        // Every clip warm through the video's own setting, so Adjust on the whole video still reaches every clip.
        #expect(viewModel.edit.warmth == 40)
        #expect(viewModel.edit.timeline.segments.allSatisfy { $0.look?.warmth == nil })
        #expect(viewModel.edit.timeline.segments.allSatisfy { viewModel.edit.lookSettings(for: $0).warmth == 40 })
        viewModel.undo()
        #expect(viewModel.edit.warmth == 0)
        #expect(viewModel.edit.timeline.segments[2].look?.warmth == -20)
    }

    @Test func aPasteThatChangesNothingSaysSo() async throws {
        let (viewModel, _) = await makeViewModel()
        viewModel.selection = .clip(viewModel.edit.timeline.segments[0].id)
        viewModel.look.copyClipLook()
        let steps = viewModel.document.history.past.count
        viewModel.look.pasteLook(on: true)
        #expect(viewModel.document.history.past.count == steps)
        // Said once the sheet has gone (0.35 s later; a busy simulator can take longer, so wait for it rather than a fixed time).
        await Wait.until { viewModel.toast.message == "Every clip already looks like this" }
        viewModel.selection = .clip(viewModel.edit.timeline.segments[1].id)
        viewModel.look.pasteLook(on: false)
        await Wait.until { viewModel.toast.message == "This clip already looks like this" }
    }

    @Test func aPasteOnOneClipKeepsOnlyWhatDiffersFromTheVideo() async throws {
        let (viewModel, _) = await makeViewModel()
        viewModel.changeEdit { $0.filter = .film }
        var first = viewModel.edit.timeline.segments[0]
        var look = ClipLook()
        look.exposure = 25
        first.look = look
        var timeline = viewModel.edit.timeline
        timeline.replaceSegment(first)
        viewModel.commit(timeline)
        viewModel.selection = .clip(first.id)
        viewModel.look.copyClipLook()
        let second = viewModel.edit.timeline.segments[1].id
        viewModel.selection = .clip(second)
        viewModel.look.pasteLook(on: false)
        let pasted = try #require(viewModel.edit.timeline.segment(id: second)?.look)
        #expect(pasted.exposure == 25)
        // The filter is the video's: the clip doesn't own a copy, so Filters on the whole video still changes it.
        #expect(pasted.filter == nil)
        #expect(pasted.background == nil)
    }

    @Test func theClipBarHoldsOnlyTheClipsOwnToolsAndPasteWaitsForACopy() async {
        let (viewModel, _) = await makeViewModel()
        viewModel.selection = .clip(viewModel.edit.timeline.segments[0].id)
        let items = viewModel.toolbarItems
        // What reaches past the clip is together in the bar's last group (owner, 28/10/2026), Studio Voice too, and carries the
        // whole video's badge.
        #expect(!items.contains { $0.id == "crop" })
        #expect(items.filter { $0.scopeBadge != nil }.map(\.id) == ["pauses", "autoEdit", "editByText", "voice", "captions", "format", "templates", "brandKit"])
        #expect(items.first { $0.id == "pasteLook" }?.style == .dimmed)
        viewModel.perform(.pasteLook)
        #expect(!viewModel.look.showsPasteLook)
    }

    /// Media on the main bar opens its own bar (as Text and Audio do): the ways to add, each opening the gallery on it, and
    /// Your library.
    @Test func mediaIsOnTheMainToolbarAndOpensItsBar() async {
        let (viewModel, _) = await makeViewModel()
        viewModel.selection = nil
        let media = viewModel.toolbarItems.first { $0.id == "addMedia" }
        #expect(media?.action == .openMenu(.media))
        viewModel.perform(.openMenu(.media))
        #expect(viewModel.toolMenu == .media)
        #expect(viewModel.toolbarItems.map(\.id) == ["mediaSplit", "mediaWindow", "mediaFullScreen", "mediaSequence", "mediaLibrary", "brandKit"])
        #expect(viewModel.timelineInput(heightClass: .regular).activeLanes == [.media])
        viewModel.perform(.addMediaAs(.window))
        #expect(viewModel.sheet == .media)
        #expect(viewModel.overlays.mediaInsertMode == .window)
        viewModel.sheet = nil
        viewModel.brand.showsLibrary = false
        viewModel.perform(.addMediaFromLibrary)
        #expect(viewModel.sheet == .media)
        #expect(viewModel.brand.showsLibrary)
        #expect(viewModel.overlays.mediaInsertMode == viewModel.overlays.lastOverlayMode)
    }
}
