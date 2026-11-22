//
//  ScriptAIServiceRunawayTests.swift
//  Cue StudioTests
//

import Foundation
import FoundationModels
import Testing
@testable import Cue_Studio

/// `ScriptAIService` with a model that runs on, and one that is cut short.
@Suite("ScriptAIService runaway answers")
@MainActor
struct ScriptAIServiceRunawayTests {
    private func request(_ range: ClosedRange<TimeInterval>) -> ScriptRequest {
        ScriptRequest(source: .prompt("Why I quit coffee"), platform: .tiktok, voice: nil, targetRange: range, language: .english)
    }

    @Test func theBoundGrowsWithTheLengthAskedFor() {
        let short = ScriptAIService.responseTokens(for: request(10...15))
        let long = ScriptAIService.responseTokens(for: request(60...120))
        #expect(short >= 600 && long > short && long <= 1_800)
    }

    /// What the model's stream holds partway, built the way the framework hands it over.
    private func partial(title: String?, blocks: [(label: String, text: String?)]) throws -> ScriptDraft.PartiallyGenerated {
        let items = blocks.map { block -> GeneratedContent in
            var properties: [(String, any ConvertibleToGeneratedContent)] = [("label", block.label)]
            if let text = block.text { properties.append(("text", text)) }
            return GeneratedContent(properties: properties, uniquingKeysWith: { first, _ in first })
        }
        var properties: [(String, any ConvertibleToGeneratedContent)] = [("blocks", GeneratedContent(elements: items))]
        if let title { properties.append(("title", title)) }
        return try ScriptDraft.PartiallyGenerated(GeneratedContent(properties: properties, uniquingKeysWith: { first, _ in first }))
    }

    @Test func whatArrivedBeforeAModelRanOnIsTheScriptWhenThereIsEnoughOfIt() throws {
        let draft = try partial(title: "Coffee", blocks: [
            ("Hook", "Hey fam, I stopped drinking coffee for thirty days and I want to tell you what happened to me."),
            ("Body", "The first week was hard, I was tired and my head hurt, but then my mornings got calmer and my focus came back."),
            ("CTA", nil),
        ])
        let rescued = ScriptAIService.rescued(draft, request: request(30...45))
        #expect(rescued?.blocks.count == 2)
        #expect(rescued?.title == "Coffee")
    }

    private func words(_ count: Int) -> String {
        Array(repeating: "word", count: count).joined(separator: " ")
    }

    @Test func aScriptThatCameInOneBlockIsRescuedWhenItHoldsMostOfOne() throws {
        let low = ReadTime.words(for: 60)
        let whole = try partial(title: "Coffee", blocks: [("Hook", words(Int(Double(low) * 0.8)))])
        #expect(ScriptAIService.rescued(whole, request: request(60...90)) != nil, "103 to 120 words of 150 in one block was a script")
        let few = try partial(title: "Coffee", blocks: [("Hook", words(46))])
        #expect(ScriptAIService.rescued(few, request: request(60...90)) == nil, "a few lines are not")
    }

    @Test func aBlockThatRanOnWithoutEndIsNotAScript() throws {
        let runaway = try partial(title: "Coffee", blocks: [("Hook", words(1_061))])
        #expect(ScriptAIService.rescued(runaway, request: request(60...90)) == nil)
    }

    @Test func aFewLinesBeforeAFailureAreNeverPassedOffAsAScript() throws {
        let draft = try partial(title: "Coffee", blocks: [("Hook", "Hey fam, I stopped.")])
        #expect(ScriptAIService.rescued(draft, request: request(30...45)) == nil)
        #expect(ScriptAIService.rescued(nil, request: request(30...45)) == nil)
    }
}
