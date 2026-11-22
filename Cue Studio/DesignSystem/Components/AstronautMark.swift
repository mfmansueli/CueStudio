//
//  AstronautMark.swift
//  Cue Studio
//

import SwiftUI

/// The astronaut seen through the avatar's window while the profile has no name or photo (owner's pick A, 22/11/2026): deep space lit from the
/// top left with four specks of starlight, and the astronaut whole down to the shoulders, which run off the foot of the window: a suit with two
/// seams and a chest panel with two lights, a collar, a pale helmet with ear pods, a dark visor with a glint and a gold star on its glass, an
/// antenna with a yellow light. Drawn in a 100 × 100 space that it fills, so it scales to any window.
struct AstronautMark: View {
    var body: some View {
        Canvas { context, size in
            let unit = min(size.width, size.height) / 100
            var layer = context
            layer.scaleBy(x: unit, y: unit)
            Self.draw(in: &layer)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static func draw(in layer: inout GraphicsContext) {
        drawSpace(in: &layer)
        drawSuit(in: &layer)
        drawHelmet(in: &layer)
    }

    /// The space behind the astronaut and its specks of light.
    private static func drawSpace(in layer: inout GraphicsContext) {
        let space = Gradient(stops: [
            .init(color: Palette.Universe.windowSpaceLight, location: 0),
            .init(color: Palette.Universe.windowSpaceMid, location: 0.45),
            .init(color: Palette.Universe.windowSpaceDeep, location: 1),
        ])
        layer.fill(
            Path(CGRect(x: 0, y: 0, width: 100, height: 100)),
            with: .radialGradient(space, center: CGPoint(x: 30, y: 22), startRadius: 0, endRadius: 90)
        )
        let specks: [(CGPoint, CGFloat, Double)] = [
            (CGPoint(x: 13, y: 17), 1.3, 1), (CGPoint(x: 86, y: 28), 1, 1), (CGPoint(x: 90, y: 60), 0.8, 0.7), (CGPoint(x: 9, y: 55), 0.8, 0.6),
        ]
        for (point, radius, opacity) in specks {
            layer.fill(disc(point, radius), with: .color(Palette.Universe.starCream.opacity(opacity)))
        }
    }

    /// The shoulders to the foot of the window, the seams, the chest panel and the collar.
    private static func drawSuit(in layer: inout GraphicsContext) {
        var suit = Path()
        suit.move(to: CGPoint(x: 12, y: 100))
        suit.addLine(to: CGPoint(x: 12, y: 90))
        suit.addCurve(to: CGPoint(x: 36, y: 69), control1: CGPoint(x: 12, y: 76), control2: CGPoint(x: 22, y: 70))
        suit.addLine(to: CGPoint(x: 64, y: 69))
        suit.addCurve(to: CGPoint(x: 88, y: 90), control1: CGPoint(x: 78, y: 70), control2: CGPoint(x: 88, y: 76))
        suit.addLine(to: CGPoint(x: 88, y: 100))
        suit.closeSubpath()
        let cloth = Gradient(colors: [Palette.Flight.coreMid, Palette.Universe.suitShade])
        layer.fill(suit, with: .linearGradient(cloth, startPoint: CGPoint(x: 50, y: 69), endPoint: CGPoint(x: 50, y: 100)))
        var seams = Path()
        seams.move(to: CGPoint(x: 27, y: 77))
        seams.addCurve(to: CGPoint(x: 26, y: 100), control1: CGPoint(x: 25, y: 85), control2: CGPoint(x: 25, y: 93))
        seams.move(to: CGPoint(x: 73, y: 77))
        seams.addCurve(to: CGPoint(x: 74, y: 100), control1: CGPoint(x: 75, y: 85), control2: CGPoint(x: 75, y: 93))
        layer.stroke(seams, with: .color(Palette.Flight.lilac.opacity(0.55)), lineWidth: 1.4)
        layer.fill(Path(roundedRect: CGRect(x: 40, y: 80, width: 20, height: 12), cornerRadius: 4), with: .color(Palette.Flight.lensRingDark.opacity(0.55)))
        layer.fill(disc(CGPoint(x: 45.5, y: 86), 2), with: .color(Palette.acc))
        layer.fill(disc(CGPoint(x: 54.5, y: 86), 2), with: .color(Palette.Flight.lilac))
        let collar = Path(ellipseIn: CGRect(x: 33, y: 63, width: 34, height: 11))
        layer.fill(collar, with: .color(Palette.Universe.suitCollar))
        layer.stroke(collar, with: .color(Palette.Flight.lilac), lineWidth: 1.4)
    }

    /// The antenna and its light, the ear pods, the helmet lit from the top left, and the visor with its glint and star.
    private static func drawHelmet(in layer: inout GraphicsContext) {
        var antenna = Path()
        antenna.move(to: CGPoint(x: 64, y: 20.5))
        antenna.addLine(to: CGPoint(x: 70, y: 9))
        layer.stroke(antenna, with: .color(Palette.Flight.lilac), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        layer.fill(disc(CGPoint(x: 70.5, y: 8), 6), with: .color(Palette.acc.opacity(0.28)))
        layer.fill(disc(CGPoint(x: 70.5, y: 8), 3), with: .color(Palette.acc))
        for x in [21.0, 73.0] {
            layer.fill(Path(roundedRect: CGRect(x: x, y: 35, width: 6, height: 14), cornerRadius: 3), with: .color(Palette.Flight.coreEdge))
        }
        let helmet = disc(CGPoint(x: 50, y: 42), 26)
        let shell = Gradient(stops: [
            .init(color: .white, location: 0), .init(color: Palette.Flight.coreMid, location: 0.55), .init(color: Palette.Flight.coreEdge, location: 1),
        ])
        layer.fill(helmet, with: .radialGradient(shell, center: CGPoint(x: 43.8, y: 30.6), startRadius: 0, endRadius: 39))
        layer.stroke(helmet, with: .color(Palette.Flight.lilac.opacity(0.7)), lineWidth: 1.4)
        let visor = Path(roundedRect: CGRect(x: 32, y: 31, width: 36, height: 26), cornerRadius: 13)
        let glass = Gradient(colors: [Palette.Flight.lensGlassLight, Palette.Flight.lensRingDark])
        layer.fill(visor, with: .linearGradient(glass, startPoint: CGPoint(x: 32, y: 31), endPoint: CGPoint(x: 68, y: 57)))
        layer.stroke(visor, with: .color(.white.opacity(0.35)), lineWidth: 1)
        var glare = Path()
        glare.move(to: CGPoint(x: 37, y: 41))
        glare.addQuadCurve(to: CGPoint(x: 46, y: 33.5), control: CGPoint(x: 39.9, y: 35.3))
        layer.stroke(glare, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        var star = Path()
        star.move(to: CGPoint(x: 61, y: 37))
        star.addQuadCurve(to: CGPoint(x: 65, y: 41), control: CGPoint(x: 61.6, y: 40.4))
        star.addQuadCurve(to: CGPoint(x: 61, y: 45), control: CGPoint(x: 61.6, y: 41.6))
        star.addQuadCurve(to: CGPoint(x: 57, y: 41), control: CGPoint(x: 60.4, y: 41.6))
        star.addQuadCurve(to: CGPoint(x: 61, y: 37), control: CGPoint(x: 60.4, y: 40.4))
        star.closeSubpath()
        layer.fill(star, with: .color(Palette.Universe.starGold))
    }

    private static func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

#if DEBUG
#Preview {
    HStack(spacing: 20) {
        AstronautMark().frame(width: 44)
        AstronautMark().frame(width: 96)
        AstronautMark().frame(width: 160)
    }
    .padding()
    .background(Palette.bg)
}
#endif
