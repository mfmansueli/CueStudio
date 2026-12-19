//
//  UpgradeFrom103StateTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// What 1.0.3 kept outside the libraries opens as it was: the "Share to universe" queue, the notifications' state with the creator's
/// reminders, the notifications 1.0.3 already handed to iOS (tapped after the update), the Logbook, the first voyage and a take's recovery note.
@MainActor
@Suite("Upgrade from 1.0.3: state")
struct UpgradeFrom103StateTests {
    private typealias Fixture = Upgrade103Fixture

    @Test func theShareQueueGoesOnWhereItWas() throws {
        let (defaults, suite) = try Fixture.defaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let queues = ShareQueueService(defaults: defaults)
        let queue = try #require(queues.queue(forTake: Fixture.id(204)))
        #expect(queue.operationID == Fixture.id(301) && queue.title == "Receta rápida")
        #expect(queue.items.map(\.network) == [.shorts, .reels, .tiktok])
        #expect(queue.items.map(\.state) == [.posted, .pending, .later])
        #expect(queues.pending?.takeID == Fixture.id(204))
        #expect(queues.later(forTake: Fixture.id(204)).map(\.network) == [.tiktok])
    }

    @Test func theNotificationsStateKeepsTheCreatorsReminders() throws {
        let (defaults, suite) = try Fixture.defaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let (state, loaded) = NotificationStateStore(defaults: defaults).load(now: .now)
        #expect(loaded == .restored)
        #expect(state.reminders.map(\.id) == [Fixture.id(401), Fixture.id(402), Fixture.id(403)])
        #expect(state.reminders.map(\.subject) == [
            .take(Fixture.id(204)), .script(Fixture.id(101)), .share(takeID: Fixture.id(204), network: .reels),
        ])
        #expect(state.reminders.map(\.title) == ["Receta rápida", "Rotina da manhã", "Receta rápida"])
        #expect(state.showsTitles && state.lastSeenVersion == "1.0.3")
        // A take's reminder now opens Takes on its video, lit, as one set from Takes does; the others go where they went.
        #expect(state.reminders.map(\.subject.destination) == [
            .takeInTakes(Fixture.id(204)), .script(Fixture.id(101)), .shareQueue(takeID: Fixture.id(204), network: .reels),
        ])
    }

    /// A notification 1.0.3 scheduled is still in iOS after the update, with 1.0.3's payload: tapped, it is read and goes where 1.0.3 meant.
    @Test func aNotification1_0_3ScheduledStillOpens() throws {
        let payloads = try #require(try Fixture.json("payloads") as? [String])
        let read = payloads.compactMap { NotificationPayload.decode($0) }
        #expect(read.count == 3)
        #expect(read.map(\.destination) == [
            .takeReview(Fixture.id(204)), .script(Fixture.id(101)), .shareQueue(takeID: Fixture.id(204), network: .reels),
        ])
        #expect(read.map(\.reminderID) == [Fixture.id(401), Fixture.id(402), Fixture.id(403)])
        #expect(read.allSatisfy { $0.campaign == .reminder })
    }

    @Test func theLogbookKeepsItsEntries() throws {
        let (defaults, suite) = try Fixture.defaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let logbook = LogbookService(defaults: defaults)
        #expect(Set(logbook.entries.map(\.text)) == [
            "Gravei a rotina da manhã em duas takes.", "Primeira receita em espanhol. ¡Listo!", "朝のルーティン、撮影完了。",
        ])
        #expect(logbook.entries.first { $0.text.hasPrefix("Gravei") }?.spokenSeconds == 52)
    }

    @Test func theFirstVoyageStaysWhereItWas() throws {
        let (defaults, suite) = try Fixture.defaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let marks = try JSONDecoder().decode(VoyageMarks.self, from: try #require(defaults.data(forKey: DefaultsKey.firstVoyage)))
        #expect(marks.stage == .notNeeded)
    }

    /// A recording 1.0.3 started and never filed comes back under its script and network, as a take of its own: its note says nothing of
    /// what it read or of a video in parts.
    @Test func aRecording1_0_3LeftBehindComesBackAsATake() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "upgrade-recovery-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let recording = folder.appending(path: "take-\(UUID().uuidString).mov")
        try Data([0]).write(to: recording)
        try Fixture.data("recovery-note").write(to: TakeRecoveryNote.url(for: recording))
        let note = try #require(TakeRecoveryNote.read(for: recording))
        #expect(note.scriptID == Fixture.id(101) && note.platform == .tiktok && note.reading == nil && note.part == nil)

        let scripts = try JSONDecoder.library.decode(ScriptLibrarySnapshot.self, from: Fixture.data("scripts")).scripts
        let takes = TakeLibraryService(repository: FakeTakeRepository())
        takes.load()
        let recovered = await TakeRecovery.recover(
            into: takes, camera: CameraSettings(), launchedAt: .now.addingTimeInterval(60), folder: folder,
            inspect: { _ in .recover(duration: 4) }, script: { id in scripts.first { $0.id == id } }
        )
        #expect(recovered == 1)
        let take = try #require(takes.takes.first)
        #expect(take.scriptID == Fixture.id(101) && take.platform == .tiktok && take.reading == nil && take.part == nil)
        #expect(take.videoKey.id == "\(Fixture.id(101).uuidString).tiktok", "it joins the morning routine's TikTok video")
    }
}
