//
//  LumaPlane.swift
//  Cue Studio
//

import Foundation

/// A small grey picture (0…1, row by row) to compare two frames: how alike they look (SSIM), how sharp one is, how far apart.
/// What a join's frames are judged with, free of any image framework.
nonisolated struct LumaPlane: Hashable, Sendable {
    var width: Int
    var height: Int
    var values: [Float]

    init(width: Int, height: Int, values: [Float]) {
        precondition(values.count == width * height, "A plane has width × height values")
        self.width = width
        self.height = height
        self.values = values
    }

    /// Luma (Rec. 709) from 8-bit RGBA or BGRA bytes.
    init(width: Int, height: Int, rgba: [UInt8], bgra: Bool = false) {
        var values = [Float](repeating: 0, count: width * height)
        for index in 0..<(width * height) {
            let red = Float(rgba[index * 4 + (bgra ? 2 : 0)]), green = Float(rgba[index * 4 + 1]), blue = Float(rgba[index * 4 + (bgra ? 0 : 2)])
            values[index] = (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
        }
        self.init(width: width, height: height, values: values)
    }

    subscript(x: Int, y: Int) -> Float { values[y * width + x] }

    /// Structural similarity (Wang et al. 2004) over 8×8 windows, stepping 4: 1 is the same picture.
    func ssim(_ other: LumaPlane) -> Double {
        guard other.width == width, other.height == height, width >= 8, height >= 8 else { return 0 }
        let c1 = 0.0001 // (0.01 × 1)²
        let c2 = 0.0009 // (0.03 × 1)²
        var total = 0.0
        var count = 0
        for top in stride(from: 0, through: height - 8, by: 4) {
            for left in stride(from: 0, through: width - 8, by: 4) {
                var sumA = 0.0, sumB = 0.0, sumAA = 0.0, sumBB = 0.0, sumAB = 0.0
                for y in top..<(top + 8) {
                    for x in left..<(left + 8) {
                        let a = Double(self[x, y]), b = Double(other[x, y])
                        sumA += a; sumB += b; sumAA += a * a; sumBB += b * b; sumAB += a * b
                    }
                }
                let n = 64.0
                let meanA = sumA / n, meanB = sumB / n
                let varA = sumAA / n - meanA * meanA, varB = sumBB / n - meanB * meanB, cov = sumAB / n - meanA * meanB
                total += ((2 * meanA * meanB + c1) * (2 * cov + c2)) / ((meanA * meanA + meanB * meanB + c1) * (varA + varB + c2))
                count += 1
            }
        }
        return count > 0 ? total / Double(count) : 0
    }

    /// How sharp the picture is: the variance of its Laplacian. A smeared frame has less of it than the frames it came from.
    var sharpness: Double {
        guard width > 2, height > 2 else { return 0 }
        var sum = 0.0, sumSquares = 0.0
        var count = 0.0
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let value = Double(4 * self[x, y] - self[x - 1, y] - self[x + 1, y] - self[x, y - 1] - self[x, y + 1])
                sum += value
                sumSquares += value * value
                count += 1
            }
        }
        let mean = sum / count
        return sumSquares / count - mean * mean
    }

    /// The mean absolute difference, 0…1.
    func difference(_ other: LumaPlane) -> Double {
        guard other.values.count == values.count, !values.isEmpty else { return 1 }
        var sum: Float = 0
        for index in values.indices { sum += abs(values[index] - other.values[index]) }
        return Double(sum) / Double(values.count)
    }

    /// Half of each, pixel by pixel: what a dissolve shows at its middle.
    func blended(with other: LumaPlane, amount: Float = 0.5) -> LumaPlane {
        LumaPlane(width: width, height: height, values: zip(values, other.values).map { $0 * (1 - amount) + $1 * amount })
    }
}
