//
//  DeviceHeatTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// A hot iPhone: the export says it takes longer, nothing else changes.
@Suite("Device heat")
struct DeviceHeatTests {
    @Test func onlyAHotIPhoneGetsTheNote() {
        #expect(DeviceHeat.exportNote(for: .nominal) == nil)
        #expect(DeviceHeat.exportNote(for: .fair) == nil)
        #expect(DeviceHeat.exportNote(for: .serious) != nil)
        #expect(DeviceHeat.exportNote(for: .critical) != nil)
    }
}
