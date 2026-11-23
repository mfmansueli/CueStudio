//
//  SupportMailTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// The two emails the app starts (App Review Guideline 1.2): Contact support and Report a problem… on a script. Each goes to Appolium Labs'
/// published address with a subject, and ends with the app's version, the system and the model, never anything else of the creator's.
@Suite("Support mail")
struct SupportMailTests {
    private let context = SupportMail.Context(appVersion: "1.0 (7)", system: "27.2.1", model: "iPhone16,1")

    private func parts(_ url: URL?) throws -> (address: String, subject: String, body: String) {
        let url = try #require(url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "mailto")
        let items = components.queryItems ?? []
        return (
            components.path,
            try #require(items.first { $0.name == "subject" }?.value),
            try #require(items.first { $0.name == "body" }?.value)
        )
    }

    @Test func contactSupportWritesToThePublishedAddressAndSaysWhichAppAndIPhone() throws {
        let mail = try parts(SupportMail.contact(context))
        #expect(mail.address == "appolium.labs@gmail.com")
        #expect(mail.subject == "Cue Studio support")
        #expect(mail.body.hasPrefix("\n\n\n"), "room to write first")
        #expect(mail.body.hasSuffix("Cue Studio 1.0 (7) · iOS 27.2.1 · iPhone16,1"))
    }

    @Test func aReportAsksWhatIsWrongAndCarriesTheScript() throws {
        let script = Script(title: "3 morning habits", text: "Drink water before you touch your phone.", platform: .tiktok)
        let mail = try parts(SupportMail.report(script, context: context))
        #expect(mail.address == SupportMail.address)
        #expect(mail.subject == "A problem with a script in Cue Studio")
        #expect(mail.body.hasPrefix("What’s wrong with this script?"))
        #expect(mail.body.contains("3 morning habits\n\nDrink water before you touch your phone."))
        #expect(!mail.body.contains("Ultra AI"), "only a script Ultra AI wrote says so")
        #expect(mail.body.hasSuffix(context.line))
    }

    @Test func aReportSaysWhenUltraAIWroteTheScript() throws {
        var script = Script(title: "Launch day", text: "Today it ships.", platform: .tiktok)
        script.draftedBy = .ultra
        let mail = try parts(SupportMail.report(script, context: context))
        #expect(mail.body.contains("Today it ships.\n\nUltra AI\n\n"))
    }

    @Test func aLongScriptIsCutSoEveryMailAppTakesTheLink() throws {
        let script = Script(title: "Long", text: String(repeating: "word ", count: 2_000), platform: .youtube)
        let mail = try parts(SupportMail.report(script, context: context))
        let excerpt = try #require(mail.body.components(separatedBy: "Long\n\n").last?.components(separatedBy: "\n\n").first)
        #expect(excerpt.count == SupportMail.reportedTextLimit + 1)
        #expect(excerpt.hasSuffix("…"))
    }

    @Test func textInAnyScriptSurvivesTheLink() throws {
        let script = Script(title: "日本語 & ?", text: "Ação = 100% · مرحبا #1", platform: .tiktok)
        let mail = try parts(SupportMail.report(script, context: context))
        #expect(mail.body.contains("日本語 & ?\n\nAção = 100% · مرحبا #1"))
    }
}
