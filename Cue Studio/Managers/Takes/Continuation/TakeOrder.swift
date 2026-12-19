//
//  TakeOrder.swift
//  Cue Studio
//

import Foundation

/// Which of a video's takes play, one after the other, in the order of the script. Pure: it knows only where each take starts and stops.
///
/// Every take that plays starts and ends later than the one before it and says words no other one says. Among the ways to do that, in order:
/// the creator's stars, the most words of the script, the newest takes. So the tries of one passage leave one take, a try that stopped early
/// never beats one that read on (unless it was recorded to redo it: `Span.isRedone`), and two takes that overlap both play when each has
/// enough of its own.
nonisolated enum TakeOrder {
    /// What a take covers of the script, in words, at its sentences.
    struct Span: Equatable, Sendable {
        let id: UUID
        let start: Int
        let end: Int
        let recordedAt: Date
        /// The creator's star, if it has it.
        var star: Star?
        /// A later take was recorded to replace it (`TakePart.redoes`): it doesn't play, unless its star counts.
        var isRedone = false

        func covers(_ other: Span) -> Bool { start <= other.start && end >= other.end }

        func overlap(with other: Span) -> Int { max(0, min(end, other.end) - max(start, other.start)) }
    }

    enum Star: Equatable, Sendable {
        case since(Date)
        /// From before its time was kept: nothing undoes it.
        case always
    }

    /// The spans that play, in order.
    static func playing(_ spans: [Span]) -> [Span] {
        let spans = spans.filter { $0.end > $0.start }
        let stars = Set(spans.filter { countsItsStar($0, among: spans) }.map(\.id))
        let standing = spans.filter { !$0.isRedone || stars.contains($0.id) }
        let order = withoutTwins(standing, stars: stars).sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        // The best way to end with each take after each take right before it (nil: it opens the video).
        var ways: [[(before: Int?, way: Way)]] = []
        var best: Way?
        for (index, span) in order.enumerated() {
            var found: [(before: Int?, way: Way)] = [(nil, Way(span, isStarred: stars.contains(span.id)))]
            for previous in order.indices.prefix(index) where follows(span, order[previous]) {
                let way = ways[previous]
                    // A take whose two neighbours leave it no words of its own only repeats them.
                    .filter { entry in entry.before.map { span.start > order[$0].end } ?? true }
                    .map { $0.way.adding(span, isStarred: stars.contains(span.id)) }
                    .max { $0 < $1 }
                if let way { found.append((previous, way)) }
            }
            ways.append(found)
            for entry in found where best.map({ $0 < entry.way }) ?? true { best = entry.way }
        }
        return best?.spans ?? []
    }

    /// The star counts until a later take reads at least the same passage (as `TakeStage.takeAfterStar` has it for whole takes).
    static func countsItsStar(_ span: Span, among spans: [Span]) -> Bool {
        switch span.star {
        case nil: false
        case .always: true
        case .since(let date): !spans.contains { $0.id != span.id && $0.recordedAt > date && $0.covers(span) }
        }
    }

    /// Whether `next` can play right after `previous`: each has words of its own worth what they repeat (a missing word is worth two said
    /// twice). Closer than that, they are two tries at one passage.
    static func follows(_ next: Span, _ previous: Span) -> Bool {
        guard next.start > previous.start, next.end > previous.end else { return false }
        let repeated = max(0, previous.end - next.start)
        return (next.start - previous.start) * 2 >= repeated && (next.end - previous.end) * 2 >= repeated
    }

    /// Tries from the same word to the same word can stand for one another: only the one that would win is worth trying.
    private static func withoutTwins(_ spans: [Span], stars: Set<UUID>) -> [Span] {
        Dictionary(grouping: spans) { [$0.start, $0.end] }.values.compactMap { twins in
            twins.max { (stars.contains($0.id) ? 1 : 0, $0.recordedAt) < (stars.contains($1.id) ? 1 : 0, $1.recordedAt) }
        }
    }

    /// One way to play the takes, and what it is worth.
    private struct Way: Comparable {
        private(set) var spans: [Span]
        private var starred: Int
        private var covered: Int
        /// When its takes were recorded, newest first.
        private var dates: [Date]

        init(_ span: Span, isStarred: Bool) {
            spans = [span]
            covered = span.end - span.start
            starred = isStarred ? covered : 0
            dates = [span.recordedAt]
        }

        func adding(_ span: Span, isStarred: Bool) -> Way {
            var way = self
            let end = spans.last?.end ?? span.start
            way.covered += span.end - max(span.start, end)
            if isStarred { way.starred += span.end - span.start }
            way.dates.insert(span.recordedAt, at: dates.firstIndex { $0 < span.recordedAt } ?? dates.count)
            way.spans.append(span)
            return way
        }

        static func < (lhs: Way, rhs: Way) -> Bool {
            if lhs.starred != rhs.starred { return lhs.starred < rhs.starred }
            if lhs.covered != rhs.covered { return lhs.covered < rhs.covered }
            return lhs.dates.lexicographicallyPrecedes(rhs.dates)
        }

        static func == (lhs: Way, rhs: Way) -> Bool { !(lhs < rhs) && !(rhs < lhs) }
    }
}
