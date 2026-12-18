//
//  ReminderSubjectTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Where a reminder the creator set opens: the script's page, Takes on the take's video (set from there), the queue's step for a network.
@Suite("ReminderSubject")
struct ReminderSubjectTests {
    @Test func eachReminderOpensWhereItWasSet() {
        let id = UUID()
        #expect(ReminderSubject.script(id).destination == .script(id))
        #expect(ReminderSubject.take(id).destination == .takeInTakes(id), "Takes on the video, not its review")
        #expect(ReminderSubject.share(takeID: id, network: .tiktok).destination == .shareQueue(takeID: id, network: .tiktok))
    }

    @Test func aTakesReminderKeepsItsPlaceInThePayload() {
        let subject = ReminderSubject.take(UUID())
        let payload = NotificationPayload(
            campaign: .reminder, destination: subject.destination, projectKey: subject.projectKey, reminderID: UUID()
        )
        #expect(NotificationPayload.decode(payload.encoded()) == payload)
    }
}
