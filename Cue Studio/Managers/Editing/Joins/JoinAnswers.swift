//
//  JoinAnswers.swift
//  Cue Studio
//

import Foundation
import os

/// What was decided at each cut ahead of its export: the frame the cut lands on (`PauseCutPicker`) and whether it morphs
/// (`MorphCutMaker`), kept per cut, by its recording's file and the seconds of it on each side. They are decided in the background
/// while the creator edits (`JoinPreparation`), so an export only draws; a cut that moves is another cut, decided again. Kept while
/// Cue runs.
nonisolated final class JoinAnswers: Sendable {
    static let shared = JoinAnswers()

    /// A cut: the file of the recording it is in, and the seconds of it where it leaves off and where it goes on.
    struct Cut: Hashable, Sendable {
        let file: String
        let end: TimeInterval
        let start: TimeInterval

        init(_ recording: URL, end: TimeInterval, start: TimeInterval) {
            file = recording.lastPathComponent
            self.end = end
            self.start = start
        }

        /// The same cut, read at another frame rate (`JoinAnswers.tolerance`).
        func isSame(as other: Cut) -> Bool {
            file == other.file && abs(end - other.end) <= JoinAnswers.tolerance && abs(start - other.start) <= JoinAnswers.tolerance
        }
    }

    /// Two cuts are one within this (a frame at 30 fps): the export may draw at another frame rate than the cut was decided at.
    static let tolerance: TimeInterval = 0.034

    private struct Answers {
        var slides: [(cut: Cut, slide: TimeInterval)] = []
        var morphs: [(cut: Cut, morphs: Bool)] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: Answers())

    /// The slide picked at `cut` (`PauseCutSlide`; 0: none); nil when it wasn't picked yet.
    func slide(at cut: Cut) -> TimeInterval? {
        state.withLock { answers in answers.slides.last { $0.cut.isSame(as: cut) }?.slide }
    }

    func setSlide(_ slide: TimeInterval, at cut: Cut) {
        state.withLock { answers in
            answers.slides.removeAll { $0.cut.isSame(as: cut) }
            answers.slides.append((cut, slide))
        }
    }

    /// Whether the cut whose real frames are at `cut`'s two times morphs (`MorphCutGate`); nil when it wasn't judged yet.
    func morphs(at cut: Cut) -> Bool? {
        state.withLock { answers in answers.morphs.last { $0.cut.isSame(as: cut) }?.morphs }
    }

    func setMorphs(_ morphs: Bool, at cut: Cut) {
        state.withLock { answers in
            answers.morphs.removeAll { $0.cut.isSame(as: cut) }
            answers.morphs.append((cut, morphs))
        }
    }
}
