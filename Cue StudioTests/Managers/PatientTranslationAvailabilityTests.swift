//
//  PatientTranslationAvailabilityTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("PatientTranslationAvailability")
struct PatientTranslationAvailabilityTests {
    private let portuguese = Locale.Language(identifier: "pt")
    private let italian = Locale.Language(identifier: "it")

    /// The answers given in turn, the last one from then on.
    private func ask(_ answers: [TranslationSupport]) async -> (support: TranslationSupport, asked: Int) {
        let fake = FakeTranslationAvailability()
        var asked = 0
        fake.whileChecking = {
            fake.support = answers[min(asked, answers.count - 1)]
            asked += 1
        }
        let patient = PatientTranslationAvailability(checker: fake, pauses: [.milliseconds(1), .milliseconds(1)])
        return (await patient.support(from: portuguese, to: italian), asked)
    }

    @Test func anUnsupportedPairIsAskedAboutAgain() async {
        let answer = await ask([.unsupported, .downloadable])
        #expect(answer.support == .downloadable && answer.asked == 2)
    }

    @Test func aPairThatStaysUnsupportedIsSaidToBe() async {
        let answer = await ask([.unsupported])
        #expect(answer.support == .unsupported && answer.asked == 3)
    }

    @Test(arguments: [TranslationSupport.installed, .downloadable])
    func anyOtherAnswerIsTakenAtOnce(support: TranslationSupport) async {
        let answer = await ask([support])
        #expect(answer.support == support && answer.asked == 1)
    }
}
