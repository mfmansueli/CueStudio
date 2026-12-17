//
//  PauseCutPicker.swift
//  Cue Studio
//

import Foundation

/// The frame picker of an export (`CutFramePicking`): for each pause cut that may slide (`PauseCutSlide.rooms`), the frames each
/// slide would show on both sides are read in one pass per side and the face found in each (Vision); the slide with the most alike
/// face, eyes open, wins (`PauseCutSlide.best`).
nonisolated struct PauseCutPicker: CutFramePicking {
    func slides(for edit: TakeEdit, take: URL, frameRate: Double) async -> [Int: TimeInterval] {
        let rooms = PauseCutSlide.rooms(in: edit, frameRate: frameRate)
        guard !rooms.isEmpty else { return [:] }
        var recordings: [UUID?: JoinFrameReader.Recording] = [:]
        var read: [(room: PauseCutSlide.Room, ends: [JoinFace?], starts: [JoinFace?])] = []
        let frame = 1 / frameRate
        for room in rooms {
            guard !Task.isCancelled else { return [:] }
            if recordings[room.recording] == nil {
                let url = room.recording.flatMap { id in edit.sources.first { $0.id == id } }.map { EditMediaFiles.url(for: $0.fileName) }
                recordings[room.recording] = await JoinFrameReader.recording(at: url ?? take)
            }
            guard let recording = recordings[room.recording] else { continue }
            // The last frame shown before the cut, and the first after it, for each slide.
            let ends = await JoinFrameReader.read(recording.url, at: room.offsets.map { room.end + $0 - frame }) {
                JoinFrameReader.face(in: $0, orientation: recording.orientation)
            }
            let starts = await JoinFrameReader.read(recording.url, at: room.offsets.map { room.start + $0 }) {
                JoinFrameReader.face(in: $0, orientation: recording.orientation)
            }
            read.append((room, ends, starts))
        }
        let usualEyes = CutFramePicker.usualEyes(read.flatMap { $0.ends + $0.starts }.compactMap(\.self))
        var slides: [Int: TimeInterval] = [:]
        for entry in read {
            if let slide = PauseCutSlide.best(in: entry.room, ends: entry.ends, starts: entry.starts, usualEyes: usualEyes), slide != 0 {
                slides[entry.room.index] = slide
            }
        }
        return slides
    }
}
