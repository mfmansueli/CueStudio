//
//  TimelineBarTests.swift
//  Cue StudioTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Cue_Studio

/// A timeline bar as VoiceOver and Voice Control know it: what it is, what it says and when it plays, the names it answers to, and the
/// moves it offers.
@Suite("Timeline bar for VoiceOver")
struct TimelineBarTests {
    private func bar(_ kind: TimelineGeometry.ItemKind, title: String, isLocked: Bool = false) -> TimelineBar {
        let id = UUID()
        return TimelineBar(
            kind: kind, id: id, pickedID: id, title: title, span: TimeSpan(start: 4, end: 21), isSelected: false, isLocked: isLocked,
            frame: CGRect(x: 0, y: 0, width: 100, height: 20)
        )
    }

    @Test func itSaysWhatItIsWhatItSaysAndWhenItPlays() {
        let music = bar(.music, title: "Quiet Hours")
        #expect(music.label == [music.kindName, "Quiet Hours", DurationText.editorRange(4, 21)].joined(separator: ", "))
        #expect(music.inputLabels == ["Quiet Hours", music.kindName])
        #expect(music.value == nil)
    }

    /// A voice-over's title is what it is: said once.
    @Test func aTitleThatIsItsKindIsSaidOnce() {
        let voice = bar(.voiceOver, title: String(localized: "Voice-over"))
        #expect(voice.label == [voice.kindName, DurationText.editorRange(4, 21)].joined(separator: ", "))
        #expect(voice.inputLabels == [voice.kindName])
    }

    @Test func whatEachBarCanDo() {
        #expect(bar(.music, title: "Song").moves == TimelineBarMove.allCases)
        #expect(bar(.voiceOver, title: "").moves == TimelineBarMove.allCases)
        #expect(bar(.blur, title: "Face").moves == [.startAtPlayhead, .endAtPlayhead], "a Blur area stays on what it covers")
        #expect(bar(.text, title: "Hi", isLocked: true).moves.isEmpty)
        #expect(bar(.text, title: "Hi", isLocked: true).value != nil)
        #expect(TimelineBarMove.allCases.allSatisfy { !$0.label.isEmpty })
    }
}
