//
//  TextBlock.swift
//  Cue Studio
//

import Foundation

/// A text's block once it is resized (two fingers, the corner handle, the Size slider) or made wider or narrower (the side
/// handles): how long its lines can be, measured at a size. What the text draws around its letters (its box's padding and
/// corners, its shadow, outline and glow) grows with its size from that one. Its lines don't: they keep the room they have on
/// the video (`room`), so every resize measures `width` again (`TextOverlayRenderer.resized`) and the words break anew:
/// fewer lines smaller, more lines bigger. A text without one sizes its lines to the frame
/// (`TextOverlayRenderer.maxWidthFraction`), as texts always did.
nonisolated struct TextBlock: Codable, Hashable, Sendable {
    /// How long the lines can be on the video, whatever the letters' size. Kept apart from `width`, which a word longer than
    /// the room makes longer: smaller again, the lines go back to it. Saved as a number, 0 for the frame's.
    enum Room: Codable, Hashable, Sendable {
        /// As long as the frame allows.
        case frame
        /// As long as the creator made them with a side handle, in points on the design's 402-point frame.
        case lines(Double)

        init(from decoder: Decoder) throws {
            let length = try decoder.singleValueContainer().decode(Double.self)
            self = length > 0 ? .lines(length) : .frame
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .frame: try container.encode(0.0)
            case .lines(let length): try container.encode(length)
            }
        }
    }

    /// Narrowest a line can be, in points on the design's frame at `size`.
    static let minimumWidth: Double = 24

    /// The longest a line can be, in points on the design's 402-point frame, at `size`: what the text is laid out with.
    var width: Double
    /// The text's size when it first got a block: what its padding, shadow and glow grow from.
    var size: Double
    /// Nil in a block saved before lines broke anew (1.0, 1.0.1): drawn as it was, and read by the next resize
    /// (`TextOverlayRenderer.room(of:)`).
    var room: Room?

    init(width: Double, size: Double, room: Room? = nil) {
        // With a room, `width` is that room at `size`: a text made ten times as big has a tenth of it here.
        let least = room == nil ? Self.minimumWidth : 1
        self.width = max(least, width.isFinite ? width : Self.minimumWidth)
        self.size = max(1, size.isFinite ? size : 1)
        self.room = room
    }

    /// How much bigger the text is now than when its block was measured.
    func scale(at textSize: Double) -> Double {
        max(0.01, textSize / size)
    }

    private enum CodingKeys: String, CodingKey {
        case width, size, room
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            width: try container.decode(Double.self, forKey: .width), size: try container.decode(Double.self, forKey: .size),
            room: try? container.decodeIfPresent(Room.self, forKey: .room)
        )
    }
}
