//
//  PersonEdgeTests.swift
//  Cue StudioTests
//

import CoreImage
import Foundation
import Testing
@testable import Cue_Studio

/// The edge of a creator put over a plain color: the room's light leaves it, and nothing else about the picture changes.
@Suite("Person edge")
struct PersonEdgeTests {
    private let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB) as Any])
    private let bounds = CGRect(x: 0, y: 0, width: 270, height: 480)

    private func filled(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CIImage {
        CIImage(color: CIColor(red: red, green: green, blue: blue)).cropped(to: bounds)
    }

    /// `left` up to `edge` points from the left, `right` after it, the two running into each other over a few points.
    private func picture(_ left: CIImage, upTo edge: CGFloat, then right: CIImage, softness: Double) -> CIImage {
        left.cropped(to: CGRect(x: 0, y: 0, width: edge, height: bounds.height)).composited(over: right)
            .clampedToExtent().applyingGaussianBlur(sigma: softness).cropped(to: bounds)
    }

    /// The person is on the left; the mask reaches four points into the room, as a person's outline does on a real take.
    private var mask: CIImage {
        picture(filled(1, 1, 1), upTo: 140, then: filled(0, 0, 0), softness: 2)
    }

    /// Dark hair against a light wall.
    private var againstALightRoom: CIImage {
        picture(filled(0.15, 0.12, 0.1), upTo: 136, then: filled(0.95, 0.9, 0.8), softness: 1)
    }

    /// Someone lit from behind (a bright line down their side) in a dark room.
    private var litFromBehind: CIImage {
        let room = picture(filled(1, 0.95, 0.85), upTo: 140, then: filled(0.06, 0.06, 0.08), softness: 0.5)
        return filled(0.3, 0.2, 0.15).cropped(to: CGRect(x: 0, y: 0, width: 132, height: bounds.height)).composited(over: room)
    }

    private func composed(_ image: CIImage, over color: OverlayColor, cleansEdge: Bool = true) throws -> [Int] {
        var effect = BackgroundEffect()
        effect.style = .color
        effect.color = color
        let render = try #require(BackgroundRender.prepare(effect, cacheKey: "edge"))
        return greens(BackgroundCompositing.apply(image, render: render, cleansEdge: cleansEdge) { _ in mask })
    }

    /// The green of the middle row, 0 to 255.
    private func greens(_ image: CIImage) -> [Int] {
        var bytes = [UInt8](repeating: 0, count: Int(bounds.width) * 4)
        context.render(
            image, toBitmap: &bytes, rowBytes: bytes.count, bounds: CGRect(x: 0, y: 240, width: bounds.width, height: 1),
            format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return stride(from: 1, to: bytes.count, by: 4).map { Int(bytes[$0]) }
    }

    private func largestDifference(_ first: [Int], _ second: [Int]) -> Int {
        zip(first, second).map { abs($0 - $1) }.max() ?? 0
    }

    // MARK: - The halo

    @Test func theRoomsLightLeavesTheEdgeOverADarkColor() throws {
        let before = try composed(againstALightRoom, over: .black, cleansEdge: false)
        let after = try composed(againstALightRoom, over: .black)
        // How much light the edge has above the person's own (31 of 255), added along the line.
        func halo(_ row: [Int]) -> Int { row.reduce(0) { $0 + max(0, $1 - 34) } }
        #expect(Double(halo(after)) < 0.7 * Double(halo(before)), "the edge keeps the room's light: \(halo(before)) → \(halo(after))")
        #expect(zip(after, before).allSatisfy { $0 <= $1 + 1 }, "the edge never gets lighter")
        // Nor darker than the person: the color can't bite into them.
        #expect(after[0 ..< 133].allSatisfy { abs($0 - 31) <= 2 })
    }

    @Test func aLightColorKeepsTheEdgeAsItWas() throws {
        let before = try composed(againstALightRoom, over: .white, cleansEdge: false)
        #expect(largestDifference(before, try composed(againstALightRoom, over: .white)) <= 1)
    }

    @Test func someoneLitFromBehindInADarkRoomKeepsTheirLight() throws {
        let before = try composed(litFromBehind, over: .black, cleansEdge: false)
        #expect(largestDifference(before, try composed(litFromBehind, over: .black)) <= 3)
    }

    // MARK: - What it leaves alone

    @Test func aBlurredRoomKeepsTheEdgeAsItWas() throws {
        var effect = BackgroundEffect()
        effect.style = .blur
        let render = try #require(BackgroundRender.prepare(effect, cacheKey: "edge"))
        let plain = greens(BackgroundCompositing.apply(againstALightRoom, render: render, cleansEdge: false) { _ in mask })
        #expect(greens(BackgroundCompositing.apply(againstALightRoom, render: render) { _ in mask }) == plain)
    }

    @Test func aPhotoShownBehindKeepsTheEdgeAsItWas() throws {
        var effect = BackgroundEffect()
        effect.style = .color
        effect.color = .black
        let render = try #require(BackgroundRender.prepare(effect, cacheKey: "edge"))
        let photo = filled(0.1, 0.1, 0.3)
        let plain = greens(BackgroundCompositing.apply(againstALightRoom, render: render, backdrop: photo, cleansEdge: false) { _ in mask })
        #expect(greens(BackgroundCompositing.apply(againstALightRoom, render: render, backdrop: photo) { _ in mask }) == plain)
    }
}
