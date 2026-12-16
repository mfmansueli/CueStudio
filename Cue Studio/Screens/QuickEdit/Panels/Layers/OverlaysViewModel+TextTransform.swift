//
//  OverlaysViewModel+TextTransform.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// A text handled on the preview: moved, resized and turned with one or two fingers (or its corner handle), or made wider or
/// narrower with its side handles. While the fingers move, the editor only moves a picture of the text; when they lift, the
/// change lands as one undo step, inside the same limits the picture kept to, so nothing jumps. Resized, its lines keep their
/// room on the video and break anew (`TextOverlayRenderer.resized`), under the fingers as when they lift. With keyframes,
/// it's the keyframe at the playhead that moves, grows and turns, its lines as they are.
extension OverlaysViewModel {
    /// A text turns to a quarter turn when it comes this close to one (4°).
    nonisolated static let rotationSnap = 4 * Double.pi / 180

    /// How the text is turned on the preview at the playhead (its keyframes' turn when they move it). A graphic draws its own
    /// turn (`TextGraphic.rotation`), so its box stays upright.
    func rotation(ofText text: TextOverlay) -> Double {
        guard text.graphic == nil else { return 0 }
        return text.keyframes.isEmpty ? text.rotation : motionState(of: .text(text.id)).rotation
    }

    /// The share of `factor` the text can take: as big as its sizes allow (or its keyframe's scales). The same limit while
    /// the fingers move as when they lift.
    func allowedScale(_ factor: Double, forText text: TextOverlay) -> Double {
        guard factor.isFinite, factor > 0 else { return 1 }
        if text.keyframes.isEmpty {
            let size = min(max(text.size * factor, TextOverlay.sizeRange.lowerBound), TextOverlay.sizeRange.upperBound)
            return size / max(1, text.size)
        }
        let current = max(0.001, motionState(of: .text(text.id)).scale)
        let range = OverlayKeyframe.scaleRange
        return min(max(current * factor, range.lowerBound), range.upperBound) / current
    }

    /// A turn stuck to the nearest quarter turn when it comes within `rotationSnap` of it.
    nonisolated static func snappedRotation(_ rotation: Double) -> (rotation: Double, snapped: Bool) {
        let quarter = Double.pi / 2
        let nearest = (rotation / quarter).rounded() * quarter
        guard abs(rotation - nearest) < rotationSnap else { return (rotation, false) }
        return (nearest, true)
    }

    /// A turn between -180° and 180°.
    nonisolated static func normalizedRotation(_ rotation: Double) -> Double {
        guard rotation.isFinite else { return 0 }
        let turned = remainder(rotation, 2 * .pi)
        return abs(turned) < 0.000_1 ? 0 : turned
    }

    /// The fingers lifted: the text moved to `center` (unit coordinates), `factor` times as big and turned to `rotation`
    /// (radians, clockwise), one undo step. With keyframes, its keyframe at the playhead takes it.
    func transformText(_ id: UUID, center: OverlayPoint, factor: Double, rotation: Double) {
        guard let text = edit.texts.first(where: { $0.id == id }) else { return }
        let turn = Self.normalizedRotation(rotation)
        beginChange()
        defer { endChange() }
        if !text.keyframes.isEmpty {
            // Clamped from the factor asked for, so a scale at its limit is the limit exactly.
            let grows = abs(allowedScale(factor, forText: text) - 1) > 0.000_1
            setAtPlayhead(of: .text(id)) { keyframe in
                keyframe.center = center.clamped
                if grows {
                    let range = OverlayKeyframe.scaleRange
                    keyframe.scale = min(max(keyframe.scale * factor, range.lowerBound), range.upperBound)
                }
                if text.graphic == nil { keyframe.rotation = turn }
            }
            if text.graphic != nil { updateText(id) { $0.graphic?.rotation = turn } }
            return
        }
        updateText(id) { text in
            let before = text
            text = Self.text(text, timesAsBig: factor)
            text.center = center.clamped
            if text.size != before.size { text.customized.insert(.size) }
            if text.graphic != nil {
                text.graphic?.rotation = turn
            } else {
                text.rotation = turn
            }
            if text.center != before.center { text.customized.insert(.position) }
        }
    }

    /// A side handle let go: the text's lines as long as `width` (points on the design's frame), its box centered on
    /// `center`; one undo step. Lines break again; its size stays.
    func setTextBlock(_ id: UUID, width: Double, center: OverlayPoint) {
        guard let text = edit.texts.first(where: { $0.id == id }), text.graphic == nil else { return }
        beginChange()
        defer { endChange() }
        updateText(id) { text in
            text = TextOverlayRenderer.text(text, withLineWidth: width)
            if text.keyframes.isEmpty {
                text.center = center.clamped
                text.customized.insert(.position)
            }
        }
        if !text.keyframes.isEmpty { setAtPlayhead(of: .text(id)) { $0.center = center.clamped } }
    }

    /// `text` `factor` times as big, its lines broken anew for its size: what a gesture shows while the fingers move and what
    /// lands when they lift, so the two are the same text. A hair's change (two fingers that only turn it) is none.
    nonisolated static func text(_ text: TextOverlay, timesAsBig factor: Double) -> TextOverlay {
        guard factor.isFinite, factor > 0 else { return text }
        let resized = TextOverlayRenderer.resized(text, to: text.size * factor)
        return abs(resized.size / max(1, text.size) - 1) > 0.000_1 ? resized : text
    }

    /// Text style's Turn: the picked text's turn at the playhead, in degrees.
    var pickedTextTurnDegrees: Double {
        guard let text = selectedText else { return 0 }
        return (Self.normalizedRotation(rotation(ofText: text)) * 180 / .pi).rounded()
    }

    /// Text style's Turn slider: the picked text turned to `degrees` (with keyframes, its keyframe at the playhead). A drag of
    /// the slider is one undo step (`beginPanelChange`).
    func setTextTurn(degrees: Double) {
        guard let text = selectedText, text.graphic == nil else { return }
        let turn = Self.normalizedRotation(degrees * .pi / 180)
        if text.keyframes.isEmpty {
            updateText(text.id, key: "textTurn.\(text.id)") { $0.rotation = turn }
        } else {
            setAtPlayhead(of: .text(text.id)) { $0.rotation = turn }
        }
    }

    /// `text` as a gesture takes it, on a preview of `size`: where it is and its picture, drawn on the video's own frame, so its
    /// lines break where the video's do and an effect's painting is found in the cache instead of painted again while the
    /// fingers wait.
    func pickUp(_ text: TextOverlay, by grip: TextGrip, in size: CGSize, displayScale: CGFloat) -> TextManipulation {
        let frame = frame(ofText: text, in: size)
        let state = motionState(of: .text(text.id))
        var picked = TextManipulation(
            id: text.id, grip: grip, center: CGPoint(x: frame.midX, y: frame.midY), box: frame.size,
            rotation: text.graphic.map(\.rotation) ?? rotation(ofText: text), shownScale: text.keyframes.isEmpty ? 1 : state.scale,
            opacity: state.opacity, lineWidth: TextOverlayRenderer.laidOutLineWidth(of: text) ?? TextOverlayRenderer.currentLineWidth(of: text)
        )
        picked.framePixels = drawnFrameWidth(of: text) / max(1, size.width)
        picked.pixels = picked.framePixels
        if text.effect == nil, text.graphic == nil {
            picked.detail = min(1, displayScale * CGFloat(max(1, picked.shownScale)) / picked.framePixels)
        }
        picked.drawing = drawing(ofText: text, width: size.width, pixels: picked.pixels, detail: picked.detail)
        picked.lines = TextOverlayRenderer.lines(of: text, frameWidth: size.width * picked.framePixels)
        return picked
    }

    /// A picture to draw away from the main thread, and what it is of (`TextManipulation.land`).
    typealias PictureAside = (work: TextPictureDrawer.Work, pixels: CGFloat, lines: TextLines)

    /// A still text at the size the fingers are at, on a preview `width` points wide: while its lines break where the picture's
    /// do, the picture only scales; when they break elsewhere (or it shows too large), it is drawn again at that size, as it
    /// will land. An effect is painted aside (what this returns), the picture scaling until it lands.
    func breakLines(of text: TextOverlay, in manipulation: inout TextManipulation, width: CGFloat, displayScale: CGFloat) -> PictureAside? {
        let resized = Self.text(text, timesAsBig: manipulation.factor)
        let frame = manipulation.framePixels
        let lines = TextOverlayRenderer.lines(of: resized, frameWidth: width * frame)
        guard manipulation.needsPicture(withLines: lines, displayScale: displayScale) else { return nil }
        let pixels = frame * CGFloat(manipulation.factor)
        guard text.effect == nil else {
            manipulation.asked = pixels
            manipulation.askedLines = lines
            return (drawingWork(ofText: resized, width: width, pixels: frame), pixels, lines)
        }
        if let drawing = drawing(ofText: resized, width: width, pixels: frame, detail: manipulation.detail) {
            manipulation.land(drawing, pixels: pixels, lines: lines)
        }
        return nil
    }

    /// The text as the preview shows it at the playhead, drawn `pixels` pixels per point on a preview `width` points wide (its
    /// effect where it is in its motion): the picture that follows the fingers while the video leaves the text out. `detail`:
    /// with how many of those pixels (`TextOverlayRenderer.drawing`).
    func drawing(ofText text: TextOverlay, width: CGFloat, pixels: CGFloat, detail: CGFloat = 1) -> TextOverlayRenderer.Drawing? {
        drawingWork(ofText: text, width: width, pixels: pixels, detail: detail)()
    }

    /// `drawing(ofText:)` as work that can be done away from the main thread (an effect painted anew takes 20 to 80 ms).
    func drawingWork(ofText text: TextOverlay, width: CGFloat, pixels: CGFloat, detail: CGFloat = 1) -> @Sendable () -> TextOverlayRenderer.Drawing? {
        let time = text.playsEffectMotion ? localTime(of: .text(text.id)) : nil
        let length = editedSpan(ofText: text.id)?.duration ?? 0
        let frameWidth = width * pixels
        return { TextOverlayRenderer.drawing(for: text, frameWidth: frameWidth, time: time, length: length, detail: detail) }
    }
}
