//
//  JoinLabFrames.swift
//  Cue StudioTests
//

import CoreImage
import CoreVideo
import Foundation
import Vision
@testable import Cue_Studio

/// The join lab's pictures: a take's frame turned upright and scaled, the face Vision finds in it (`JoinFace`), small grey planes of
/// the face or the whole frame to compare, and frame sheets (rows of face crops) written as JPEGs.
@MainActor
final class JoinLabFrames {
    let context = CIContext(options: [.cacheIntermediates: false])

    /// `buffer` upright, scaled to `width` (its height follows), as a BGRA buffer.
    func upright(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, width: Int) throws -> CVPixelBuffer {
        var image = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        let scale = Double(width) / image.extent.width
        image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let height = Int((image.extent.height).rounded()) & ~1
        var made: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true]
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &made)
        guard let made else { throw CocoaError(.featureUnsupported) }
        context.render(image, to: made)
        return made
    }

    /// The face Vision finds (the largest), nil when none.
    nonisolated func face(in buffer: CVPixelBuffer) -> JoinFace? {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, options: [:]).perform([request])
        guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
        func openness(_ region: VNFaceLandmarkRegion2D?) -> Double {
            guard let points = region?.normalizedPoints, points.count >= 4 else { return 0 }
            let xs = points.map(\.x), ys = points.map(\.y)
            let width = (xs.max() ?? 0) - (xs.min() ?? 0)
            // The box is taller than wide: the eye's height in box units is scaled to its own width.
            let height = ((ys.max() ?? 0) - (ys.min() ?? 0)) * face.boundingBox.height / max(0.001, face.boundingBox.width)
            return width > 0 ? Double(height / width) : 0
        }
        return JoinFace(
            box: face.boundingBox, yaw: face.yaw?.doubleValue, roll: face.roll?.doubleValue, pitch: face.pitch?.doubleValue,
            leftEye: openness(face.landmarks?.leftEye), rightEye: openness(face.landmarks?.rightEye),
            mouth: openness(face.landmarks?.innerLips)
        )
    }

    /// A face's square (its box grown by `margin` on each side, 0…1 with Vision's bottom-left origin), clamped to the frame.
    static func square(around box: CGRect, margin: Double = 0.35) -> CGRect {
        let side = max(box.width, box.height) * (1 + 2 * margin)
        var square = CGRect(x: box.midX - side / 2, y: box.midY - side / 2, width: side, height: side)
        square = square.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return square
    }

    /// The part of `buffer` inside `region` (0…1, bottom-left origin) as a CIImage of `size` × `size` points... squeezed if not square.
    func crop(_ buffer: CVPixelBuffer, region: CGRect, size: Int) -> CIImage {
        let image = CIImage(cvPixelBuffer: buffer)
        let extent = image.extent
        let rect = CGRect(
            x: region.minX * extent.width, y: region.minY * extent.height, width: region.width * extent.width, height: region.height * extent.height
        )
        return image.cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: Double(size) / rect.width, y: Double(size) / rect.height))
    }

    /// A grey plane of `image` (its extent from 0, 0) at `size` × `size`.
    func plane(_ image: CIImage, size: Int) -> LumaPlane {
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: Double(size) / image.extent.width, y: Double(size) / image.extent.height))
        context.render(
            scaled, toBitmap: &bytes, rowBytes: size * 4, bounds: CGRect(x: 0, y: 0, width: size, height: size), format: .RGBA8,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return LumaPlane(width: size, height: size, rgba: bytes)
    }

    /// The face region of a frame as a grey plane.
    func facePlane(_ buffer: CVPixelBuffer, region: CGRect, size: Int = 96) -> LumaPlane {
        plane(crop(buffer, region: region, size: size), size: size)
    }

    /// Rows of pictures side by side (each `tile` × `tileHeight`, square by default), one row under the other, first row on top, as a JPEG.
    func writeSheet(_ rows: [[CIImage]], tile: Int, tileHeight: Int? = nil, to url: URL) throws {
        let high = tileHeight ?? tile
        let columns = rows.map(\.count).max() ?? 0
        let gap = 4
        var sheet = CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.1)).cropped(
            to: CGRect(x: 0, y: 0, width: columns * (tile + gap), height: rows.count * (high + gap))
        )
        for (rowIndex, row) in rows.enumerated() {
            for (column, image) in row.enumerated() {
                let scaled = image.transformed(by: CGAffineTransform(scaleX: Double(tile) / image.extent.width, y: Double(high) / image.extent.height))
                let placed = scaled.transformed(by: CGAffineTransform(
                    translationX: Double(column * (tile + gap)) - scaled.extent.minX,
                    y: Double((rows.count - 1 - rowIndex) * (high + gap)) - scaled.extent.minY
                ))
                sheet = placed.composited(over: sheet)
            }
        }
        try JoinLabMedia.writeJPEG(sheet, to: url, context: context)
    }
}
