//
//  UltraConsentServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

/// Ultra AI's permission is its own: allowing or revoking it leaves Apple Intelligence's switch as it was, and it is remembered.
@MainActor
@Suite("Ultra AI permission")
struct UltraConsentServiceTests {
    @Test func grantedAndRevokedApartFromAppleIntelligence() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let privacy = PrivacyPreferencesService(defaults: defaults.defaults, writer: FakeScriptWriter())
        let appleWas = privacy.usesOnDeviceAI
        let consent = UltraConsentService(defaults: defaults.defaults, now: { TestData.now })
        #expect(!consent.isGranted)
        consent.grant()
        #expect(UltraConsentService(defaults: defaults.defaults).grantedAt == TestData.now)
        #expect(privacy.usesOnDeviceAI == appleWas)
        consent.revoke()
        #expect(!UltraConsentService(defaults: defaults.defaults).isGranted)
        #expect(privacy.usesOnDeviceAI == appleWas)
    }

    /// The disclosure changed (App Review, 09/12/2026): a permission given to the one-line version allows nothing, and its key is erased at
    /// launch, so every creator sees what is sent before the next request.
    @Test func aPermissionGivenToTheOldDisclosureAsksAgain() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        defaults.defaults.set(TestData.now, forKey: "ultra.consent.v1")
        let consent = UltraConsentService(defaults: defaults.defaults)
        #expect(!consent.isGranted)
        #expect(defaults.defaults.object(forKey: "ultra.consent.v1") == nil)
        #expect(UltraConsentService.key == "ultra.consent.v2")
        consent.grant()
        #expect(defaults.defaults.object(forKey: "ultra.consent.v2") is Date)
        #expect(UltraConsentService(defaults: defaults.defaults).isGranted)
    }
}
