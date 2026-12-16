//
//  TextManipulation.swift
//  Cue Studio
//

import UIKit
import Foundation

/// A text a gesture on the preview is moving, resizing, turning or making wider: how it was when the gesture began, how far
/// the gesture has taken it, and its picture. The video leaves the text out meanwhile (`OverlaysViewModel.beginOverlayDrag`),
/// so the picture is the only copy. It is moved, scaled and turned as it is, and drawn again only when the size the fingers
/// reached breaks the lines elsewhere (or a side tab does), or shows it too large to stay sharp.
struct TextManipulation {
    let id: UUID
    /// This gesture: a picture drawn for an earlier one never lands on it (`TextPictureDrawer`).
    let gesture = UUID()
    let grip: TextGrip
    /// Its box's middle on the preview when the gesture began.
    let center: CGPoint
    /// Its box on the preview then, its keyframe's scale included.
    let box: CGSize
    /// Its turn then, in radians, clockwise (a graphic's own turn for a graphic).
    let rotation: Double
    /// Its keyframe's scale at the playhead (1 without keyframes): the picture is drawn at the text's own size.
    let shownScale: Double
    /// How opaque it shows at the playhead.
    let opacity: Double
    /// Its longest line when the gesture began, in points on the design's frame (a side tab's start).
    let lineWidth: Double

    /// Moved since, in points on the preview (stuck to the middle near it).
    var offset: CGSize = .zero
    /// Times as big (within its limits).
    var factor: Double = 1
    /// Turned since (stuck to straight near it).
    var turn: Double = 0
    /// A side tab: its lines' new length, in points on the design's frame.
    var newLineWidth: Double?
    /// Its picture and how many pixels per point of the preview it was drawn at (at the text's own size: one drawn twice as
    /// big has twice as many).
    var drawing: TextOverlayRenderer.Drawing?
    var pixels: CGFloat = 1
    /// How many pixels per point of the preview the video draws it at: the picture is drawn on the same frame, so its lines
    /// break where the video's do.
    var framePixels: CGFloat = 1
    /// How many of those pixels it is drawn with: no more than the screen shows (`TextOverlayRenderer.drawing`).
    var detail: CGFloat = 1
    /// The picture's lines, and the text's at the size the fingers are at now.
    var lines = TextLines()
    var wantedLines = TextLines()
    /// The picture was drawn again at another size: the box is the picture's.
    private(set) var isBrokenAnew = false
    /// A picture being drawn away from the main thread: its pixels per point, and its lines.
    var asked: CGFloat?
    var askedLines: TextLines?
    /// Its turn is stuck to straight now, and its middle to the frame's middle lines.
    var turnSnapped = false
    var guides: (vertical: Bool, horizontal: Bool) = (false, false)

    /// Its box's middle now.
    var currentCenter: CGPoint { CGPoint(x: center.x + offset.width, y: center.y + offset.height) }

    /// Its turn now.
    var currentRotation: Double { rotation + turn }

    /// Its box on the preview now: grown by the gesture, or as its lines were broken again.
    var currentBox: CGSize {
        if grip.isSide || isBrokenAnew, let drawing {
            let points = CGFloat(shownScale * factor) / max(0.001, pixels)
            return CGSize(width: drawing.box.width * points, height: drawing.box.height * points)
        }
        return CGSize(width: box.width * CGFloat(factor), height: box.height * CGFloat(factor))
    }

    /// The picture's size on the preview, the room around the box its shadow or effect draws in included.
    var pictureSize: CGSize {
        guard let drawing else { return currentBox }
        let points = CGFloat(shownScale * factor) / max(0.001, pixels)
        return CGSize(width: drawing.image.size.width * points, height: drawing.image.size.height * points)
    }

    /// A side tab: how far the box's middle has moved so the other side stays where it was (half the width it gained, along
    /// the text's own line).
    var sideHeldOffset: CGSize {
        let grown = (currentBox.width - box.width) / 2 * (grip == .trailing ? 1 : -1)
        return CGSize(width: grown * CGFloat(cos(rotation)), height: grown * CGFloat(sin(rotation)))
    }

    /// The picture's sharpness: drawn again bigger once it shows this much bigger than it was drawn (or is being drawn).
    func needsSharperPicture(displayScale: CGFloat) -> Bool {
        CGFloat(shownScale * factor) * displayScale > max(pixels, asked ?? 0) * detail * Self.sharpness
    }

    /// Whether the size the fingers reached needs another picture: the text's `lines` aren't the picture's there (nor the
    /// one's being drawn), or it shows too large. Back to the picture's own lines, one still being drawn isn't needed.
    mutating func needsPicture(withLines lines: TextLines, displayScale: CGFloat) -> Bool {
        wantedLines = lines
        let shown = CGFloat(shownScale * factor) * displayScale
        if lines.look(like: self.lines), shown <= pixels * detail * Self.sharpness {
            asked = nil
            askedLines = nil
            return false
        }
        guard let asked, let askedLines else { return true }
        return !lines.look(like: askedLines) || shown > asked * detail * Self.sharpness
    }

    /// A picture of the text at a size the fingers were at, `pixels` per point of its own size, lands. One drawn aside can come
    /// late: it takes the place of a picture whose lines are no longer right, never of one whose lines are.
    mutating func land(_ picture: TextOverlayRenderer.Drawing, pixels: CGFloat, lines: TextLines) {
        guard lines.look(like: wantedLines) || !self.lines.look(like: wantedLines) else { return }
        drawing = picture
        self.pixels = pixels
        self.lines = lines
        isBrokenAnew = true
        if pixels == asked {
            asked = nil
            askedLines = nil
        }
    }

    /// How much larger than it was drawn a picture can show.
    private static let sharpness: CGFloat = 1.35
}
