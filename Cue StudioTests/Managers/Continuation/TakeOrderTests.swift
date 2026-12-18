//
//  TakeOrderTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Which takes play, from where each starts and stops in a script of 100 words.
@Suite("TakeOrder")
struct TakeOrderTests {
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Take `number`, recorded in that order, with a star given after take `starred`.
    private func take(_ number: Int, _ words: Range<Int>, starred: Double? = nil) -> TakeOrder.Span {
        TakeOrder.Span(
            id: Self.id(number), start: words.lowerBound, end: words.upperBound, recordedAt: Self.start.addingTimeInterval(Double(number)),
            star: starred.map { .since(Self.start.addingTimeInterval($0)) }
        )
    }

    private static func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", number)) ?? UUID()
    }

    /// The takes that play, by number.
    private func playing(_ takes: TakeOrder.Span...) -> [Int] {
        let played = TakeOrder.playing(takes)
        #expect(TakeOrder.playing(takes.reversed()) == played, "whatever the order they come in")
        return played.compactMap { span in (0...99).first { Self.id($0) == span.id } }
    }

    @Test func theScriptDecidesTheOrder() {
        #expect(playing(take(1, 60..<100), take(2, 0..<30), take(3, 30..<60)) == [2, 3, 1])
        #expect(playing(take(1, 0..<30), take(2, 60..<100)) == [1, 2], "with a gap")
        #expect(playing().isEmpty && playing(take(1, 5..<5)).isEmpty)
    }

    @Test func oneTryStandsForEachPassage() {
        let first = take(1, 0..<30), last = take(5, 60..<100)
        #expect(playing(first, take(2, 30..<60), take(3, 30..<60), take(4, 30..<60), last) == [1, 4, 5], "the newest")
        #expect(playing(first, take(2, 30..<60), take(3, 30..<40), last) == [1, 2, 5], "not one that stopped early")
        #expect(playing(take(1, 0..<50), take(2, 8..<58)) == [2], "a retry that began a bit later is a retry")
    }

    /// Redo this part: the redo stands for what it redid even when it stops earlier, and the words it didn't reach stay missing
    /// (18/12/2026, on the iPhone 15 Pro: the longer first try played). The creator's star still comes first.
    @Test func aRedoStandsForTheTakeItRedidEvenWhenShorter() {
        let first = take(1, 0..<30), last = take(5, 60..<100)
        var redone = take(2, 30..<60)
        redone.isRedone = true
        #expect(playing(first, redone, take(3, 30..<45), last) == [1, 3, 5])
        var starred = take(2, 30..<60, starred: 2.5)
        starred.isRedone = true
        #expect(playing(first, starred, take(3, 30..<45), last) == [1, 2, 5], "a star counts over a redo")
    }

    @Test func theStarComesFirstUntilALaterTryReadsAsMuch() {
        let first = take(1, 0..<30), last = take(5, 60..<100)
        #expect(playing(first, take(2, 30..<60, starred: 3.5), take(3, 30..<60), last) == [1, 2, 5])
        #expect(playing(first, take(2, 30..<60, starred: 2.5), take(3, 30..<60), last) == [1, 3, 5])
        #expect(playing(first, take(2, 30..<60, starred: 2.5), take(3, 30..<50), last) == [1, 2, 5])
        #expect(playing(take(1, 0..<100, starred: 1.5), take(2, 0..<50), take(3, 50..<100)) == [1], "a starred whole take")
    }

    @Test func takesThatOverlapBothPlayWhenEachHasItsOwnWords() {
        #expect(playing(take(1, 0..<50), take(2, 40..<100)) == [1, 2])
        #expect(playing(take(1, 0..<50), take(2, 20..<100)) == [1, 2])
        #expect(playing(take(1, 0..<50), take(2, 50..<100), take(3, 40..<100)) == [1, 3], "a newer try that starts a little before")
    }

    /// Reading on a little into the next part never makes the newest try lose its own.
    @Test func aNewerOpeningThatRunsOverStillStands() {
        #expect(playing(take(1, 0..<30), take(2, 30..<60), take(3, 60..<100), take(4, 0..<38)) == [4, 2, 3])
    }

    /// A take across a join, with no words of its own, would only say again what its neighbours say.
    @Test func aTakeWithNothingOfItsOwnDoesntPlay() {
        #expect(playing(take(1, 0..<30), take(2, 30..<60), take(3, 60..<100), take(4, 20..<50)) == [1, 2, 3])
    }

    @Test func wholeTakesAndParts() {
        #expect(playing(take(1, 0..<100), take(2, 0..<100)) == [2])
        #expect(playing(take(1, 0..<100), take(2, 0..<50), take(3, 50..<100)) == [2, 3], "done again in two")
        #expect(playing(take(1, 0..<50), take(2, 50..<100), take(3, 0..<100)) == [3], "done again at once")
        #expect(playing(take(1, 0..<30), take(2, 30..<60), take(3, 0..<60), take(4, 60..<100)) == [3, 4])
        #expect(playing(take(1, 0..<100), take(2, 40..<60)) == [1], "its middle again: it would have to be cut")
    }

    /// The quick way gives what trying every way gives, on 300 made-up videos.
    @Test func itFindsTheBestOfEveryWay() {
        var random = SeededGenerator(seed: 17)
        for _ in 0..<300 {
            let takes = (1...Int.random(in: 1...8, using: &random)).map { number in
                let start = 5 * Int.random(in: 0..<18, using: &random)
                let star = Int.random(in: 0..<5, using: &random) == 0 ? Double(number) + 0.5 : nil
                return take(number, start..<min(100, start + 5 * Int.random(in: 1...12, using: &random)), starred: star)
            }
            #expect(TakeOrder.playing(takes) == exhaustive(takes))
        }
    }

    private func exhaustive(_ takes: [TakeOrder.Span]) -> [TakeOrder.Span] {
        let order = takes.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        let stars = Set(takes.filter { TakeOrder.countsItsStar($0, among: takes) }.map(\.id))
        var best: [TakeOrder.Span] = []
        func worth(_ way: [TakeOrder.Span]) -> (Int, Int, [Date]) {
            let words = Set(way.flatMap { Array($0.start..<$0.end) })
            return (way.filter { stars.contains($0.id) }.reduce(0) { $0 + $1.end - $1.start }, words.count, way.map(\.recordedAt).sorted(by: >))
        }
        func isWorthMore(_ one: [TakeOrder.Span], than other: [TakeOrder.Span]) -> Bool {
            let one = worth(one), other = worth(other)
            if one.0 != other.0 { return one.0 > other.0 }
            return one.1 != other.1 ? one.1 > other.1 : other.2.lexicographicallyPrecedes(one.2)
        }
        func grow(_ way: [TakeOrder.Span], from index: Int) {
            if isWorthMore(way, than: best) { best = way }
            for next in order.indices.dropFirst(index) {
                if let last = way.last, !TakeOrder.follows(order[next], last) { continue }
                if way.count > 1, order[next].start <= way[way.count - 2].end { continue }
                grow(way + [order[next]], from: next + 1)
            }
        }
        grow([], from: 0)
        return best
    }
}
