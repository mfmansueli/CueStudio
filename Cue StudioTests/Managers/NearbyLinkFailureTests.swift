//
//  NearbyLinkFailureTests.swift
//  Cue StudioTests
//

import Network
import Testing
@testable import Cue_Studio

/// What a listener or browser that failed leads to: the Local Network message only for the system's refusal, a restart with the same code
/// for anything else (a network change), each wait longer, up to 15 s.
struct NearbyLinkFailureTests {
    @Test func onlyTheSystemsRefusalSaysLocalNetworkIsOff() {
        #expect(NearbyLink.reaction(to: .dns(NearbyLink.localNetworkDenied), restarts: 0) == .sayLocalNetworkOff)
        #expect(NearbyLink.reaction(to: .dns(NearbyLink.localNetworkDenied), restarts: 3) == .sayLocalNetworkOff)
    }

    @Test func aNetworkChangeStartsAgainWithLongerWaits() {
        let failure = NWError.posix(.ENETDOWN)
        let waits = (0..<7).map { NearbyLink.reaction(to: failure, restarts: $0) }
        #expect(waits == [1, 2, 4, 8, 15, 15, 15].map { .restart(after: $0) })
        #expect(NearbyLink.reaction(to: .dns(-65_554), restarts: 0) == .restart(after: 1))
        #expect(NearbyLink.reaction(to: nil, restarts: 0) == .restart(after: 1))
    }
}
