//
//  ProfileMiniUniverse.swift
//  Cue Studio
//

import SwiftUI

/// The universe in small on the Profile's card (owner's redesign, 21/10/2026), in lines of light (owner's pick, 22/11/2026): the core in the
/// creator's light, breathing in its halo, and three orbits drawn as continuous lines that fade toward the back and turn slowly. One planet per
/// network shared to this year (`networks`, the most shared nearest), each in its network's colour going round at its own pace with the light of
/// its orbit gathered just behind it, in its colour; the nearest carries a small moon. Empty, a pale ghost of the first planet waits on the
/// nearest orbit, sending out a fine ring. A network new to the card is born on it (`births`, `ProfileUniverseRow`): a white flash with sparks
/// that cools to its colour while its light comes in. Reduce Motion: everything at rest. Decorative.
struct ProfileMiniUniverse: View {
    let core: CoreColor
    let networks: [Platform]
    /// When each new planet starts being born; a planet not in it is simply there.
    var births: [Platform: Date] = [:]

    static let size: CGFloat = 104
    /// How long a birth takes: the flash, then the cooling to the network's colour.
    static let birthDuration = 1.4
    /// Seconds for each orbit's planet to go round, nearest first, and which way.
    private static let laps: [Double] = [14, 22, 34]
    private static let radii: [CGFloat] = [0.23, 0.35, 0.47]
    /// How much of its orbit the light behind a planet covers.
    private static let trailSpan = 100 * Double.pi / 180

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        AmbientTimeline { ambient in
            let time = reduceMotion ? 0 : ambient.seconds
            Canvas { canvas, size in
                draw(in: &canvas, size: size, time: time, now: ambient.date)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityHidden(true)
    }

    private static func direction(_ index: Int) -> Double { index.isMultiple(of: 2) ? 1 : -1 }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, time: Double, now: Date) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let planets = Array(networks.prefix(Self.radii.count))
        for index in Self.radii.indices where index >= planets.count {
            drawFadingOrbit(index, in: &canvas, center: center, size: size, time: time)
        }
        for index in planets.indices {
            let radius = size.width * Self.radii[index]
            canvas.stroke(circle(center, radius), with: .color(Palette.ink.opacity(0.07 - 0.01 * Double(index))), lineWidth: 1)
        }
        drawCore(in: &canvas, center: center, time: time)
        if planets.isEmpty {
            drawGhost(at: point(center, radius: size.width * Self.radii[0], angle: 0), in: &canvas, time: time)
            return
        }
        for (index, platform) in planets.enumerated() {
            let angle = Double(index) * 2.1 + Self.direction(index) * time / Self.laps[index] * 2 * .pi
            let orbit = size.width * Self.radii[index]
            let spot = point(center, radius: orbit, angle: angle)
            let age = births[platform].map { now.timeIntervalSince($0) } ?? Self.birthDuration
            guard age >= 0 else {
                drawGhost(at: spot, in: &canvas, time: time)
                continue
            }
            let birth = min(1, age / Self.birthDuration)
            // The flash is the first quarter; then the white cools to the network's colour and the light behind it comes in.
            let cooling = max(0, (birth - 0.25) / 0.75)
            drawTrail(of: platform, index: index, center: center, orbit: orbit, angle: angle, strength: cooling, in: &canvas)
            let radius = CGFloat(6 - index)
            let color = Palette.ink.mix(with: platform.tint, by: cooling)
            canvas.drawLayer { layer in
                layer.addFilter(.shadow(color: color.opacity(0.7), radius: 4))
                layer.fill(circle(spot, radius), with: .color(color))
            }
            if birth < 1 { drawFlash(at: spot, radius: radius, birth: birth, in: &canvas) }
            if index == 0 {
                let moon = point(spot, radius: radius + 4, angle: -angle * 3)
                canvas.fill(circle(moon, 1.6), with: .color(Palette.ink.opacity(0.9 * cooling)))
            }
        }
    }

    /// An orbit with no planet: a continuous line, brightest at one side and fading round to the other, turning at its orbit's pace.
    private func drawFadingOrbit(_ index: Int, in canvas: inout GraphicsContext, center: CGPoint, size: CGSize, time: Double) {
        let radius = size.width * Self.radii[index]
        let turn = Self.direction(index) * time / Self.laps[index] * 2 * .pi
        let strength = [1, 0.8, 0.6][index]
        let fade = Gradient(stops: [
            .init(color: Palette.ink.opacity(0.34 * strength), location: 0),
            .init(color: Palette.ink.opacity(0.07 * strength), location: 0.5),
            .init(color: Palette.ink.opacity(0.02 * strength), location: 1),
        ])
        let bright = point(center, radius: radius, angle: turn + .pi * 1.25)
        let dim = point(center, radius: radius, angle: turn + .pi * 0.25)
        canvas.stroke(circle(center, radius), with: .linearGradient(fade, startPoint: bright, endPoint: dim), lineWidth: 1)
    }

    /// The light of a planet's orbit gathered behind it, in its colour, brightest at the planet.
    private func drawTrail(
        of platform: Platform, index: Int, center: CGPoint, orbit: CGFloat, angle: Double, strength: Double, in canvas: inout GraphicsContext
    ) {
        guard strength > 0 else { return }
        let start = angle - Self.direction(index) * Self.trailSpan
        var trail = Path()
        let steps = 24
        for step in 0...steps {
            let spot = point(center, radius: orbit, angle: start + (angle - start) * Double(step) / Double(steps))
            if step == 0 { trail.move(to: spot) } else { trail.addLine(to: spot) }
        }
        let light = Gradient(colors: [platform.tint.opacity(0), platform.tint.opacity(0.8 * strength)])
        canvas.stroke(
            trail,
            with: .linearGradient(light, startPoint: point(center, radius: orbit, angle: start), endPoint: point(center, radius: orbit, angle: angle)),
            style: StrokeStyle(lineWidth: 1.6 - 0.1 * CGFloat(index), lineCap: .round)
        )
    }

    /// The first planet before it exists: a pale sphere that sends out a fine ring every 2.8 s.
    private func drawGhost(at spot: CGPoint, in canvas: inout GraphicsContext, time: Double) {
        let pulse = time.truncatingRemainder(dividingBy: 2.8) / 2.8
        if time > 0 {
            canvas.stroke(circle(spot, 4.5 * (1 + 1.4 * pulse)), with: .color(Palette.Universe.starCream.opacity(0.5 * (1 - pulse))), lineWidth: 1)
        }
        let glass = Gradient(colors: [Palette.ink.opacity(0.32), Palette.ink.opacity(0.06)])
        let sphere = circle(spot, 4.5)
        canvas.fill(sphere, with: .radialGradient(glass, center: CGPoint(x: spot.x - 1, y: spot.y - 1.4), startRadius: 0, endRadius: 6.3))
        canvas.stroke(sphere, with: .color(Palette.ink.opacity(0.3)), lineWidth: 0.8)
    }

    /// A birth's flash: a white halo that shrinks back into the planet, and four sparks thrown out and fading.
    private func drawFlash(at spot: CGPoint, radius: CGFloat, birth: Double, in canvas: inout GraphicsContext) {
        let fade = 1 - birth
        let halo = radius * (1.6 + 1.2 * fade)
        canvas.fill(
            circle(spot, halo),
            with: .radialGradient(
                Gradient(colors: [Palette.ink.opacity(0.9 * fade), Palette.ink.opacity(0.35 * fade), Palette.ink.opacity(0)]),
                center: spot, startRadius: 0, endRadius: halo
            )
        )
        let reach = radius + 3 + 7 * birth
        var sparks = Path()
        for corner in 0..<4 {
            let angle = Double(corner) * .pi / 2 + .pi / 4
            sparks.move(to: point(spot, radius: reach - 2.5, angle: angle))
            sparks.addLine(to: point(spot, radius: reach, angle: angle))
        }
        canvas.stroke(sparks, with: .color(Palette.Universe.starCream.opacity(fade)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    /// The core: its glow breathing every 3.6 s, and the ball lit from the top left in its four stops.
    private func drawCore(in canvas: inout GraphicsContext, center: CGPoint, time: Double) {
        let breath = (1 + sin(time / 3.6 * 2 * .pi)) / 2
        let glow = Color(hex: core.glow.hex)
        let halo = 22 + 6 * breath
        canvas.fill(
            circle(center, halo),
            with: .radialGradient(
                Gradient(colors: [glow.opacity(core.glow.opacity * (0.7 + 0.3 * breath)), glow.opacity(0)]),
                center: center, startRadius: 0, endRadius: halo
            )
        )
        let stops = core.stops
        let ball = CGRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22)
        canvas.fill(Path(ellipseIn: ball), with: .radialGradient(
            Gradient(stops: [
                .init(color: Color(hex: stops.highlight), location: 0),
                .init(color: Color(hex: stops.light), location: 0.3),
                .init(color: Color(hex: stops.body), location: 0.62),
                .init(color: Color(hex: stops.edge), location: 1),
            ]),
            center: CGPoint(x: ball.minX + ball.width * 0.38, y: ball.minY + ball.height * 0.34), startRadius: 0, endRadius: 15
        ))
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func point(_ center: CGPoint, radius: CGFloat, angle: Double) -> CGPoint {
        CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
}
