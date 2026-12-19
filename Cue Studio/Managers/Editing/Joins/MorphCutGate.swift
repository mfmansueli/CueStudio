//
//  MorphCutGate.swift
//  Cue Studio
//

import Foundation

/// Whether a join can be morphed or must stay a plain cut (the editor's Punch in, or nothing), from what the two frames say: the
/// optical flow between them has to explain the face (where it can't, something appeared, closed or turned, and the frames
/// made there smear) and almost all of the picture (a hand passing, the light changing), and the face can't have moved or
/// turned far. Measured on the 15 Pro on 17/12: with the face 5% unexplained or less, the frames made matched the real ones
/// (SSIM of the face 0.91–0.99, sharpness kept); from 8% on they fell to 0.63–0.82 and smeared.
nonisolated enum MorphCutGate {
    /// The most of the face the flow may leave unexplained.
    static let faceUnexplained = 0.05
    /// The most of the whole picture.
    static let pictureUnexplained = 0.2
    /// The most the face may move (face widths) or turn (radians).
    static let faceMove = 0.3
    static let faceTurn = 0.2

    enum Verdict: String, Sendable {
        case morph
        case plainCut
    }

    /// The verdict and, for a plain cut, why.
    static func verdict(faceUnexplained face: Double, pictureUnexplained picture: Double, move: Double, turn: Double) -> (Verdict, String?) {
        if face < 0 || picture < 0 { return (.plainCut, "no flow") }
        if face > faceUnexplained { return (.plainCut, "face unexplained") }
        if picture > pictureUnexplained { return (.plainCut, "picture unexplained") }
        if move > faceMove { return (.plainCut, "face moved") }
        if turn > faceTurn { return (.plainCut, "head turned") }
        return (.morph, nil)
    }
}
