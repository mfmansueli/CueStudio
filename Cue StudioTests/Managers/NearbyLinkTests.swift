//
//  NearbyLinkTests.swift
//  Cue StudioTests
//

import Foundation
import os
import Testing
@testable import Cue_Studio

/// Both ends of the remote link in one process, over real Bonjour on this Mac's network. A Mac whose test host can't use the
/// local network (Local Network off for the app that runs the tests, or a sandbox around it) can't validate the link: the
/// test is then cancelled as not validated, never failed and never left waiting. Once the two ends are connected, every
/// step has a few seconds, so the whole test stays well under its limit (a test over it costs the run a restart of the
/// test host).
@Suite("NearbyLink", .serialized, .timeLimit(.minutes(1)))
struct NearbyLinkTests {
    /// What one end reported, in order.
    private typealias Events = OSAllocatedUnfairLock<[RemoteTransportEvent]>

    /// Long enough for Bonjour on the same Mac to find and connect the two ends.
    private static let connecting = Duration.seconds(15)
    /// Long enough for one message between two connected ends on the same Mac.
    private static let step = Duration.seconds(5)

    /// The event at `index` (0 is the first) of one end, waiting up to `timeout`; nil when it never came.
    private static func event(_ index: Int, of events: Events, within timeout: Duration) async -> RemoteTransportEvent? {
        let deadline = ContinuousClock.now + timeout
        while true {
            let arrived = events.withLock { list -> RemoteTransportEvent? in list.count > index ? list[index] : nil }
            if let arrived { return arrived }
            guard ContinuousClock.now < deadline, !Task.isCancelled else { return nil }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private static func isLocalNetworkRefusal(_ event: RemoteTransportEvent?) -> Bool {
        if case .failed(let message) = event { message == NearbyLink.localNetworkMessage } else { false }
    }

    @Test func aRemoteWithTheCodeConnectsAndControlsTheTeleprompter() async throws {
        let code = RemotePairing.makeCode()
        let hostEvents = Events(initialState: [])
        let remoteEvents = Events(initialState: [])
        let host = NearbyLink(hosting: true, code: code, deviceName: "Teleprompter") { event in hostEvents.withLock { $0.append(event) } }
        let remote = NearbyLink(hosting: false, code: code, deviceName: "Remote") { event in remoteEvents.withLock { $0.append(event) } }
        defer {
            host.stop()
            remote.stop()
        }
        host.start()
        remote.start()

        let remoteSaw = await Self.event(0, of: remoteEvents, within: Self.connecting)
        guard case .connected(let teleprompterName) = remoteSaw else {
            let hostFirst = hostEvents.withLock { $0.first }
            if remoteSaw == nil || Self.isLocalNetworkRefusal(remoteSaw) || Self.isLocalNetworkRefusal(hostFirst) {
                let seen = "the remote reported \(String(describing: remoteSaw)), the teleprompter \(String(describing: hostFirst))"
                try Test.cancel("Not validated: this test host can't use the local network (\(seen))")
            }
            Issue.record("The remote reported \(String(describing: remoteSaw))")
            return
        }
        #expect(teleprompterName == "Teleprompter")
        let hostSaw = await Self.event(0, of: hostEvents, within: Self.step)
        guard case .connected(let remoteName) = hostSaw else {
            Issue.record("The teleprompter reported \(String(describing: hostSaw))")
            return
        }
        #expect(remoteName == "Remote")

        remote.send(.command(.togglePlay))
        let command = await Self.event(1, of: hostEvents, within: Self.step)
        guard case .received(let message) = command else {
            Issue.record("The teleprompter reported \(String(describing: command))")
            return
        }
        #expect(message == .command(.togglePlay))

        host.send(.status(.idle))
        let status = await Self.event(1, of: remoteEvents, within: Self.step)
        guard case .received(let reply) = status else {
            Issue.record("The remote reported \(String(describing: status))")
            return
        }
        #expect(reply == .status(.idle))
    }
}
