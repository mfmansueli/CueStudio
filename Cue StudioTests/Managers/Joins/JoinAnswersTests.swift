//
//  JoinAnswersTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The answers decided at each cut ahead of the export (`JoinAnswers`): kept per cut, by its recording's file and its times.
@Suite("JoinAnswers")
struct JoinAnswersTests {
    private let take = URL(filePath: "/tmp/take-\(UUID().uuidString).mov")

    @Test func anAnswerIsKeptForItsCut() {
        let answers = JoinAnswers()
        let cut = JoinAnswers.Cut(take, end: 2.367, start: 3.6)
        #expect(answers.morphs(at: cut) == nil, "nothing decided yet")
        answers.setMorphs(true, at: cut)
        answers.setSlide(0.033, at: cut)
        #expect(answers.morphs(at: JoinAnswers.Cut(take, end: 2.367, start: 3.6)) == true)
        #expect(answers.slide(at: JoinAnswers.Cut(take, end: 2.367, start: 3.6)) == 0.033)
        // Read at another frame rate, within a frame at 30 fps: the same cut.
        #expect(answers.morphs(at: JoinAnswers.Cut(take, end: 2.367 + 1.0 / 60, start: 3.6)) == true)
        answers.setMorphs(false, at: cut)
        #expect(answers.morphs(at: cut) == false, "decided again, the new answer")
    }

    /// A cut moved by an edit is another cut: it is decided again.
    @Test func aMovedCutIsAskedAgain() {
        let answers = JoinAnswers()
        answers.setMorphs(true, at: JoinAnswers.Cut(take, end: 2.367, start: 3.6))
        #expect(answers.morphs(at: JoinAnswers.Cut(take, end: 2.367, start: 3.9)) == nil)
        #expect(answers.morphs(at: JoinAnswers.Cut(take, end: 2.1, start: 3.6)) == nil)
        #expect(answers.morphs(at: JoinAnswers.Cut(URL(filePath: "/tmp/other.mov"), end: 2.367, start: 3.6)) == nil)
    }
}
