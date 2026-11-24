//
//  CuePresentationTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
@testable import Cue_Studio

/// A presentation hands what it presents the app's services again (`CuePresentation`): on a Mac a presented screen that reads one
/// stopped the app when it presented something of its own (DESIGN_PROJECT §66). The services set at the root reach the presentation,
/// and the presented screen gets the same objects, the recorder's session too.
@MainActor
@Suite("Presentations hand on the services")
struct CuePresentationTests {
    /// What the screen under test read.
    @MainActor
    private final class Seen {
        var services: AppServices?
        var presentation: PresentationService?
        var starter: ScriptStarter?
        var logbook: LogbookService?
        var session: SessionSetupService?
    }

    /// A presented screen: it reads the three services the Mac stopped on, and the session.
    private struct PresentedScreen: View {
        let seen: Seen
        @Environment(PresentationService.self) private var presentation: PresentationService?
        @Environment(ScriptStarter.self) private var starter: ScriptStarter?
        @Environment(LogbookService.self) private var logbook: LogbookService?
        @Environment(SessionSetupService.self) private var session: SessionSetupService?

        var body: some View {
            let _ = record() // swiftlint:disable:this redundant_discardable_let
            Color.clear.frame(width: 10, height: 10)
        }

        private func record() {
            seen.presentation = presentation
            seen.starter = starter
            seen.logbook = logbook
            seen.session = session
        }
    }

    /// What a presentation modifier reads where it is attached.
    private struct Presenter: View {
        let seen: Seen
        @Environment(\.appServices) private var services

        var body: some View {
            let _ = record() // swiftlint:disable:this redundant_discardable_let
            Color.clear.frame(width: 10, height: 10)
        }

        private func record() {
            seen.services = services
        }
    }

    private func draw(_ view: some View) {
        _ = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 100, height: 100))
    }

    @Test func theRootsServicesReachEveryPresentation() {
        let services = AppServices.preview
        let seen = Seen()
        draw(Presenter(seen: seen).environment(services))
        #expect(seen.services?.presentation === services.presentation)
        #expect(seen.services?.logbook === services.logbook)
    }

    @Test func thePresentedScreenGetsTheSameServicesAndSession() {
        let services = AppServices.preview
        let session = SessionSetupService(preferences: services.preferences)
        let seen = Seen()
        draw(PresentedScreen(seen: seen).presentedEnvironment(services: services, session: session))
        #expect(seen.presentation === services.presentation)
        #expect(seen.starter === services.starter)
        #expect(seen.logbook === services.logbook)
        #expect(seen.session === session)
    }

    /// Without the services (a preview, a view a test hosts bare) the screen gets what was there, and no session where none is.
    @Test func withoutServicesNothingIsInvented() {
        let seen = Seen()
        draw(PresentedScreen(seen: seen).presentedEnvironment(services: nil, session: nil))
        #expect(seen.presentation == nil && seen.session == nil)
    }
}
