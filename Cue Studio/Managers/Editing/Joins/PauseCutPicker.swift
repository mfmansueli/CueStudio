//
//  PauseCutPicker.swift
//  Cue Studio
//

import Foundation

/// The frame picker of an export (`CutFramePicking`): for each pause cut that may slide (`PauseCutSlide.rooms`), the frames each
/// slide would show on both sides are read in one pass per side and the face found in each (Vision); the slide with the most alike
/// face, eyes open, wins (`PauseCutSlide.best`). A cut picked before keeps its pick (`JoinAnswers`).
nonisolated struct PauseCutPicker: CutFramePicking {
    var answers = JoinAnswers.shared

    func slides(for edit: TakeEdit, take: URL, frameRate: Double, cap: Int?) async -> [Int: TimeInterval] {
        let rooms = PauseCutSlide.rooms(in: edit, frameRate: frameRate)
        guard !rooms.isEmpty else { return [:] }
        var recordings: [UUID?: JoinFrameReader.Recording] = [:]
        var slides: [Int: TimeInterval] = [:]
        var open: [(room: PauseCutSlide.Room, cut: JoinAnswers.Cut, recording: JoinFrameReader.Recording)] = []
        for room in rooms {
            if recordings[room.recording] == nil {
                let url = room.recording.flatMap { id in edit.sources.first { $0.id == id } }.map { EditMediaFiles.url(for: $0.fileName) }
                recordings[room.recording] = await JoinFrameReader.recording(at: url ?? take)
            }
            guard let recording = recordings[room.recording] else { continue }
            let cut = JoinAnswers.Cut(recording.url, end: room.end, start: room.start)
            if let slide = answers.slide(at: cut) {
                if slide != 0 { slides[room.index] = slide }
            } else {
                open.append((room, cut, recording))
            }
        }
        // Not picked yet: the longest pauses first, as many as `cap` lets (all of them in the background).
        let order = JoinChecks.ordered(open.map(\.room.index), in: edit)
        let picked = order.compactMap { index in open.first { $0.room.index == index } }.prefix(cap ?? open.count)
        var read: [(room: PauseCutSlide.Room, cut: JoinAnswers.Cut, ends: [JoinFace?], starts: [JoinFace?])] = []
        let frame = 1 / frameRate
        for entry in picked {
            guard !Task.isCancelled else { break }
            let (room, recording) = (entry.room, entry.recording)
            // The last frame shown before the cut, and the first after it, for each slide.
            let ends = await JoinFrameReader.read(recording.url, at: room.offsets.map { room.end + $0 - frame }) {
                JoinFrameReader.face(in: $0, orientation: recording.orientation)
            }
            let starts = await JoinFrameReader.read(recording.url, at: room.offsets.map { room.start + $0 }) {
                JoinFrameReader.face(in: $0, orientation: recording.orientation)
            }
            read.append((room, entry.cut, ends, starts))
        }
        guard !Task.isCancelled else { return slides }
        let usualEyes = CutFramePicker.usualEyes(read.flatMap { $0.ends + $0.starts }.compactMap(\.self))
        for entry in read {
            let slide = PauseCutSlide.best(in: entry.room, ends: entry.ends, starts: entry.starts, usualEyes: usualEyes) ?? 0
            answers.setSlide(slide, at: entry.cut)
            if slide != 0 { slides[entry.room.index] = slide }
        }
        return slides
    }
}
