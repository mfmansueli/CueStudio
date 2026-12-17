//
//  JoinSoundDeviceTests.swift
//  Cue StudioTests
//

import AVFoundation
import Foundation
import Testing
@testable import Cue_Studio

/// Sound at a join on this iPhone's takes (links, only read): today's cut (0.12 s of the pause kept each side, a 12 ms dip to
/// silence), a hard cut, and the room's own tone under the join (`RoomTone`, the pause as long as the script's punctuation asks,
/// `PausePlan`), inside one take and between two. Measured without listening (`JoinSoundMetrics`: the level's step, a hole
/// under it, a click), and the natural pauses measured on the takes. Clips in `Documents/JoinLab/sound`; printed as `JOIN SOUND …`.
///
/// Opt-in and on a device: `CUE_DEVICE="<iPhone>" scripts/test.sh device JoinSoundDeviceTests`.
@MainActor
@Suite(
    "Join lab: sound at the join",
    .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["CUE_JOIN_E2E"] != nil),
    .timeLimit(.minutes(5))
)
struct JoinSoundDeviceTests {
    private let padding = 0.12
    /// What the tone method keeps of real sound on each side before the tone takes over.
    private let edge = 0.05

    private struct Take {
        var samples: [Float]
        var rate: Double
        var pauses: [TimeSpan]
        var marks: [PausePlan.Mark?]
        var url: URL
        var index = 0
        var label = ""
    }

    /// The take's sound and pauses. The marks would come from the take's script (the recognizer's words came back without
    /// punctuation on 17/12), so the lab leaves them unknown: every pause keeps an unmarked pause's length.
    private func load(_ url: URL) async -> Take? {
        guard let sound = try? await JoinLabMedia.samples(of: url), !sound.samples.isEmpty else { return nil }
        let pauses = PauseFinder.pauses(levels: JoinLabMedia.levels(sound.samples, rate: sound.rate))
        return Take(samples: sound.samples, rate: sound.rate, pauses: pauses, marks: Array(repeating: nil, count: pauses.count), url: url)
    }

    private func slice(_ take: Take, _ from: TimeInterval, _ to: TimeInterval) -> [Float] {
        let start = max(0, Int(from * take.rate)), end = min(take.samples.count, Int(to * take.rate))
        return start < end ? Array(take.samples[start..<end]) : []
    }

    private func line(_ name: String, _ report: JoinSoundMetrics.Report) -> String {
        String(format: "%@ floor step %.1f dB hole %.1f dB click %.1f", name, report.floorStep, report.hole, report.click)
    }

    @Test func soundAcrossPausesAndTakes() async throws {
        KeepScreenAwake.enable()
        let folder = try JoinLabMedia.folder("sound")
        let links = try JoinLabMedia.linkedTakes()
        defer { JoinLabMedia.remove(links) }
        let catalog = JoinLabMedia.catalog()
        var lines: [String] = []
        func log(_ text: String) {
            print("JOIN SOUND \(text)")
            lines.append(text)
        }
        var takes: [Take] = []
        for (index, link) in links.enumerated() {
            guard var take = await load(link) else { continue }
            take.index = index
            take.label = index < catalog.count ? catalog[index].label : "take \(index)"
            takes.append(take)
        }
        for line in naturalPauses(takes) { log(line) }
        var worst: [String: [JoinSoundMetrics.Report]] = [:]
        let began = ContinuousClock.now
        var clips = 0
        for take in takes {
            for (index, pause) in take.pauses.enumerated() where pause.duration >= 0.5 {
                if ContinuousClock.now - began > .seconds(200) { break }
                let rate = take.rate
                let fade = Int(RoomTone.fade * rate)
                // Today: the pause cut but 0.12 s each side, a 12 ms dip; a hard cut at the same places.
                let a = slice(take, max(0, pause.start - 1.5), pause.start + padding)
                let b = slice(take, pause.end - padding, min(Double(take.samples.count) / rate, pause.end + 1.5))
                let dipped = RoomTone.dipped(a, b, fade: Int(EditedComposition.cutFade * rate))
                let hard = a + b
                // The tone: real sound to 0.05 s into the pause, then the room's tone for what the punctuation keeps.
                let kept = PausePlan.kept(take.marks[index] ?? .unmarked)
                let toneA = slice(take, pause.start + edge, pause.end - edge)
                let tone = RoomTone.make(from: toneA, count: Int(kept * rate) + 2 * fade, rate: rate)
                let ownA = slice(take, max(0, pause.start - 1.5), pause.start + edge)
                let ownB = slice(take, pause.end - edge, min(Double(take.samples.count) / rate, pause.end + 1.5))
                let gap = max(0, Int((kept - 2 * edge) * rate))
                let toned = RoomTone.join(ownA, ownB, toneA: tone, toneB: tone, gap: gap, fade: fade)
                let reports = [
                    ("today", JoinSoundMetrics.measure(dipped, rate: rate, join: a.count)),
                    ("hard", JoinSoundMetrics.measure(hard, rate: rate, join: a.count)),
                    ("tone", worse(
                        JoinSoundMetrics.measure(toned, rate: rate, join: ownA.count),
                        JoinSoundMetrics.measure(toned, rate: rate, join: ownA.count + gap)
                    )),
                ]
                for (name, report) in reports { worst["within \(name)", default: []].append(report) }
                log("\(take.label) pause \(String(format: "%.2f", pause.duration)) s mark \(take.marks[index]?.rawValue ?? "?") · "
                    + reports.map { line($0.0, $0.1) }.joined(separator: " · "))
                if clips < 3 {
                    let opening = max(0, pause.start - 1.5)
                    try await JoinSoundClips.write(
                        take: take.url, first: (opening, pause.start + padding), second: pause.end - padding, sound: dipped, rate: rate,
                        to: folder.appending(path: "within-\(clips + 1)-today.mp4")
                    )
                    try await JoinSoundClips.write(
                        take: take.url, first: (opening, pause.start + edge), second: pause.end - edge - Double(gap) / rate, sound: toned,
                        rate: rate, to: folder.appending(path: "within-\(clips + 1)-room-tone.mp4")
                    )
                    clips += 1
                }
            }
        }
        // Between takes: the end of one take's speech to the start of the other's.
        for pair in JoinLabMedia.pairs(catalog) {
            if ContinuousClock.now - began > .seconds(230) { break }
            guard let a = takes.first(where: { $0.index == pair.from }), let b = takes.first(where: { $0.index == pair.to }) else { continue }
            guard let lastSpeech = a.pauses.last?.end, let firstPause = b.pauses.first else { continue }
            let rate = a.rate
            let fade = Int(RoomTone.fade * rate)
            let endOfA = speechEnd(of: a, after: lastSpeech)
            let startOfB = speechStart(of: b, before: firstPause.start)
            let headA = slice(a, max(0, endOfA - 1.5), endOfA + padding)
            let tailB = slice(b, max(0, startOfB - padding), startOfB + 1.5)
            let dipped = RoomTone.dipped(headA, tailB, fade: Int(EditedComposition.cutFade * rate))
            let toneA = RoomTone.make(from: longestPause(of: a), count: Int(0.5 * rate) + 2 * fade, rate: rate)
            let toneB = RoomTone.make(from: longestPause(of: b), count: Int(0.5 * rate) + 2 * fade, rate: rate, seed: 2)
            let ownA = slice(a, max(0, endOfA - 1.5), endOfA + edge)
            let ownB = slice(b, max(0, startOfB - edge), startOfB + 1.5)
            let gap = Int(0.4 * rate)
            let toned = RoomTone.join(ownA, ownB, toneA: toneA, toneB: toneB, gap: gap, fade: fade)
            let reports = [
                ("today", JoinSoundMetrics.measure(dipped, rate: rate, join: headA.count)),
                ("tone", worse(
                    JoinSoundMetrics.measure(toned, rate: rate, join: ownA.count),
                    JoinSoundMetrics.measure(toned, rate: rate, join: ownA.count + gap)
                )),
            ]
            for (name, report) in reports { worst["between \(name)", default: []].append(report) }
            log("\(a.label) → \(b.label) · " + reports.map { line($0.0, $0.1) }.joined(separator: " · "))
        }
        for key in worst.keys.sorted() {
            let reports = worst[key] ?? []
            func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
            log(String(
                format: "SUMMARY %@ n %d · floor step median %.1f max %.1f dB · hole median %.1f max %.1f dB · click median %.1f max %.1f · clicks over 3: %d",
                key, reports.count, median(reports.map(\.floorStep)), reports.map(\.floorStep).max() ?? 0, median(reports.map(\.hole)),
                reports.map(\.hole).max() ?? 0, median(reports.map(\.click)), reports.map(\.click).max() ?? 0, reports.filter { $0.click > 3 }.count
            ))
        }
        try lines.joined(separator: "\n").write(to: folder.appending(path: "sound.txt"), atomically: true, encoding: .utf8)
    }

    /// How long the creator's own pauses are, after each mark.
    private func naturalPauses(_ takes: [Take]) -> [String] {
        var natural: [PausePlan.Mark: [Double]] = [:]
        for take in takes {
            for (pause, mark) in zip(take.pauses, take.marks) { natural[mark ?? .unmarked, default: []].append(pause.duration) }
        }
        return PausePlan.Mark.allCases.compactMap { mark in
            let values = (natural[mark] ?? []).sorted()
            guard !values.isEmpty else { return nil }
            return String(
                format: "natural pause after %@ · n %d · median %.2f s · quartiles %.2f–%.2f s · plan keeps %.2f s", mark.rawValue, values.count,
                values[values.count / 2], values[values.count / 4], values[values.count * 3 / 4], PausePlan.kept(mark)
            )
        }
    }

    private func worse(_ one: JoinSoundMetrics.Report, _ two: JoinSoundMetrics.Report) -> JoinSoundMetrics.Report {
        JoinSoundMetrics.Report(floorStep: max(one.floorStep, two.floorStep), hole: max(one.hole, two.hole), click: max(one.click, two.click))
    }

    /// Where the speech ends: the take's last loud moment after `after`.
    private func speechEnd(of take: Take, after: TimeInterval) -> TimeInterval {
        let levels = JoinLabMedia.levels(take.samples, rate: take.rate)
        let limit = PauseFinder.threshold(of: levels)
        let last = levels.lastIndex { $0 >= limit } ?? levels.count - 1
        return max(after, Double(last + 1) * PauseFinder.interval)
    }

    /// Where the speech starts: the take's first loud moment before `before`.
    private func speechStart(of take: Take, before: TimeInterval) -> TimeInterval {
        let levels = JoinLabMedia.levels(take.samples, rate: take.rate)
        let limit = PauseFinder.threshold(of: levels)
        let first = levels.firstIndex { $0 >= limit } ?? 0
        return min(before, Double(first) * PauseFinder.interval)
    }

    /// The take's longest pause, without its edges: the room's own sound.
    private func longestPause(of take: Take) -> [Float] {
        guard let pause = take.pauses.max(by: { $0.duration < $1.duration }) else { return [] }
        return slice(take, pause.start + edge, pause.end - edge)
    }
}
