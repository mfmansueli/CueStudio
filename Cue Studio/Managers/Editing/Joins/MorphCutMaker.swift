//
//  MorphCutMaker.swift
//  Cue Studio
//

#if !targetEnvironment(simulator)
import AVFoundation
import Foundation
import ImageIO
import VideoToolbox

/// The morph cut on an iPhone (`MorphCutMaking`; the frame processors don't exist in the Simulator): for each cut that may morph
/// (`MorphCutPlan`), in order, the real frames on each side are read, the face found in each and the optical flow between them
/// measured; the gate (`MorphCutGate`) passes it or keeps the plain cut, until `MorphCutPlan.limit` pass. The frames of a join that
/// passed are made when the compositor reaches it (`MorphFrames`): the same two frames, VideoToolbox's low-latency interpolation,
/// back in the recording's own pixel format.
nonisolated struct MorphCutMaker: MorphCutMaking {
    typealias Recording = JoinFrameReader.Recording

    /// What was judged ahead of the export, and judged here.
    var answers = JoinAnswers.shared

    /// The cuts judged ahead of the export morph; one not judged yet is judged here, at most `JoinChecks.exportCap` of them.
    func morphs(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> MorphFrames? {
        let (recordings, candidates) = await Self.candidates(in: plan, take: take, frameRate: frameRate, shortSide: shortSide)
        // One renderer per frame size, made once: the first use loads the model.
        let renderers = Renderers()
        let passed = await judged(candidates, in: plan.drawn, recordings: recordings, renderers: renderers, cap: JoinChecks.exportCap)
        guard !passed.isEmpty, !Task.isCancelled else { return nil }
        let joined = recordings
        return MorphFrames(frameRate: frameRate, joins: passed) { join in
            guard let recording = joined[join.recording] else { return nil }
            return Self.waiting { await Self.frames(for: join, in: recording, renderers: renderers) }?.buffers
        }
    }

    /// Every cut of `plan` that may morph and wasn't judged yet is judged now, and the answers kept (`JoinAnswers`): the editor runs it
    /// in the background once an edit settles (`JoinPreparation`).
    func prepare(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async {
        let (recordings, candidates) = await Self.candidates(in: plan, take: take, frameRate: frameRate, shortSide: shortSide)
        _ = await judged(candidates, in: plan.drawn, recordings: recordings, renderers: Renderers(), cap: nil)
    }

    private func judged(
        _ candidates: [MorphCutPlan.Join], in edit: TakeEdit, recordings: [UUID?: Recording], renderers: Renderers, cap: Int?
    ) async -> [MorphCutPlan.Join] {
        await MorphCutChoice(answers: answers, cap: cap).morphing(candidates, in: edit, file: { recordings[$0]?.url }, check: { join in
            guard let recording = recordings[join.recording], let renderer = renderers.renderer(for: recording) else { return false }
            return await Self.refusal(of: join, in: recording, renderer: renderer) == nil
        })
    }

    /// Why each cut that may morph keeps the plain cut (nil: it morphs), in order: what the gate saw, for the device tests.
    func refusals(for plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?) async -> [String?] {
        let (recordings, candidates) = await Self.candidates(in: plan, take: take, frameRate: frameRate, shortSide: shortSide)
        let renderers = Renderers()
        var refusals: [String?] = []
        for join in candidates.prefix(MorphCutPlan.attempts) {
            guard let recording = recordings[join.recording], let renderer = renderers.renderer(for: recording) else {
                refusals.append("no recording or renderer")
                continue
            }
            refusals.append(await Self.refusal(of: join, in: recording, renderer: renderer))
        }
        return refusals
    }

    /// The recordings `plan` plays and its cuts that may morph (`MorphCutPlan.joins`).
    private static func candidates(
        in plan: RenderPlan, take: URL, frameRate: Double, shortSide: Double?
    ) async -> ([UUID?: Recording], [MorphCutPlan.Join]) {
        let edit = plan.drawn
        var recordings: [UUID?: Recording] = [:]
        recordings[nil] = await JoinFrameReader.recording(at: take)
        for source in edit.sources where edit.timeline.segments.contains(where: { $0.sourceID == source.id }) {
            recordings[source.id] = await JoinFrameReader.recording(at: EditMediaFiles.url(for: source.fileName))
        }
        let candidates = MorphCutPlan.joins(in: edit, frameRate: frameRate) { id in
            guard let recording = recordings[id] else { return .infinity }
            // The recording's own: the frames are made at its size, and an export never scales a recording up (`ExportFrameSize`), so a
            // 4K export of a 1080p take is drawn at 1080p and morphs like it (15 Pro, 18/12/2026: the same frames, 0.13–0.17 s a morph).
            // A 4K recording keeps the plain cut: the frame processors refuse 2160 × 3840.
            return Double(min(recording.width, recording.height))
        }
        return (recordings, candidates)
    }

    /// The renderers of an export, by frame size; the compositor asks for one join's frames at a time.
    private final class Renderers: @unchecked Sendable {
        private var made: [String: MorphCutRenderer] = [:]
        private let lock = NSLock()

        func renderer(for recording: Recording) -> MorphCutRenderer? {
            lock.withLock {
                let key = "\(recording.width)x\(recording.height)"
                if let renderer = made[key] { return renderer }
                let renderer = try? MorphCutRenderer(width: recording.width, height: recording.height)
                made[key] = renderer
                return renderer
            }
        }
    }

    // MARK: - The gate

    /// Why the picture doesn't let `join` morph; nil when it does: a face on both sides, the flow explaining it and almost all the
    /// picture, the face barely moving or turning (the lab's measures, `MorphCutGate`).
    private static func refusal(of join: MorphCutPlan.Join, in recording: Recording, renderer: MorphCutRenderer) async -> String? {
        guard let (a, b) = await pair(for: join, in: recording) else { return "frames not read" }
        guard let faceA = JoinFrameReader.face(in: a, orientation: recording.orientation),
              let faceB = JoinFrameReader.face(in: b, orientation: recording.orientation) else { return "no face" }
        let box = MorphCutPlan.storedBox(faceA.box.union(faceB.box), orientation: recording.orientation)
        guard let flow = try? await renderer.flow(from: a, to: b, face: box) else { return "no flow" }
        let verdict = MorphCutGate.verdict(
            faceUnexplained: flow.faceInconsistency, pictureUnexplained: flow.inconsistency,
            move: faceA.shift(to: faceB).move, turn: faceA.turn(to: faceB)
        )
        return verdict.0 == .morph ? nil : (verdict.1 ?? "gate")
    }

    // MARK: - The frames

    /// A join's frames, passed between tasks.
    private final class Made: @unchecked Sendable {
        let buffers: [CVPixelBuffer]
        init(_ buffers: [CVPixelBuffer]) { self.buffers = buffers }
    }

    /// The real frames on each side of `join`, copied out of the reader (they outlive its pass).
    private static func pair(for join: MorphCutPlan.Join, in recording: Recording) async -> (CVPixelBuffer, CVPixelBuffer)? {
        let read = await JoinFrameReader.read(recording.url, at: [join.before, join.after]) { copy($0) }
        guard read.count == 2, let a = read[0] ?? nil, let b = read[1] ?? nil else { return nil }
        return (a, b)
    }

    /// The frames between the join's two real frames, as the recording stores its frames (32BGRA, its size, its color).
    private static func frames(for join: MorphCutPlan.Join, in recording: Recording, renderers: Renderers) async -> Made? {
        guard let renderer = renderers.renderer(for: recording), let (a, b) = await pair(for: join, in: recording),
              let made = try? await renderer.frames(between: a, and: b, count: MorphCutPlan.count, method: .lowLatency)
        else { return nil }
        var frames: [CVPixelBuffer] = []
        for buffer in made {
            // The real frame's color: the made frames sit between real ones and must not shift.
            guard let out = copy(buffer, width: recording.width, height: recording.height, attachmentsFrom: a) else { return nil }
            frames.append(out)
        }
        return Made(frames)
    }

    /// `buffer` copied into a new 32BGRA buffer (`width` × `height`, its own size by default), with `attachmentsFrom`'s color.
    private static func copy(_ buffer: CVPixelBuffer, width: Int? = nil, height: Int? = nil, attachmentsFrom source: CVPixelBuffer? = nil) -> CVPixelBuffer? {
        var transfer: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transfer)
        guard let transfer else { return nil }
        defer { VTPixelTransferSessionInvalidate(transfer) }
        let attributes: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
        var out: CVPixelBuffer?
        CVPixelBufferCreate(
            nil, width ?? CVPixelBufferGetWidth(buffer), height ?? CVPixelBufferGetHeight(buffer), kCVPixelFormatType_32BGRA,
            attributes as CFDictionary, &out
        )
        guard let out else { return nil }
        CVBufferPropagateAttachments(source ?? buffer, out)
        guard VTPixelTransferSessionTransferImage(transfer, from: buffer, to: out) == noErr else { return nil }
        return out
    }

    /// `work` waited for on this thread: the compositor asks for a frame and draws it before the next.
    private static func waiting(_ work: @escaping @Sendable () async -> Made?) -> Made? {
        final class Box: @unchecked Sendable { var value: Made? }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            box.value = await work()
            done.signal()
        }
        done.wait()
        return box.value
    }
}
#endif
