//
//  AIModelAnswersTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Private Cloud Compute's languages are asked over the network: a yes or a no is kept, so a script in an Auto-detected variant asks it once,
/// and a lookup that didn't answer is asked again the next time.
@Suite("AI model answers")
struct AIModelAnswersTests {
    private actor Counter {
        var count = 0
        func next() -> Int {
            count += 1
            return count
        }
    }

    @Test func aCloudAnswerIsKeptAndAnUnansweredOneIsAskedAgain() async {
        let answers = AIModelAnswers()
        let counter = Counter()
        let british = Locale(identifier: "en-GB")
        for _ in 0..<3 {
            let support = await answers.cloudSupport(british) {
                _ = await counter.next()
                return .supported
            }
            #expect(support == .supported)
        }
        #expect(await counter.count == 1)

        let portuguese = Locale(identifier: "pt-PT")
        for _ in 0..<2 {
            let support = await answers.cloudSupport(portuguese) {
                _ = await counter.next()
                return .unknown
            }
            #expect(support == .unknown)
        }
        #expect(await counter.count == 3)
    }

    @Test func aCloudAnswerIsAskedAgainOnceItsLifetimeIsOver() async {
        let answers = AIModelAnswers(cloudLifetime: .zero)
        let counter = Counter()
        for _ in 0..<2 {
            _ = await answers.cloudSupport(Locale(identifier: "fr-CA")) {
                _ = await counter.next()
                return .unsupported
            }
        }
        #expect(await counter.count == 2)
    }
}
