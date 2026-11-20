//
//  ShareIntegrationConfigurationTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

@Suite("ShareIntegrationConfiguration")
struct ShareIntegrationConfigurationTests {
    @Test func emptyBlankAndUnexpandedValuesMeanNotSet() {
        let configuration = ShareIntegrationConfiguration(tikTokClientKey: "", tikTokRedirectURI: "  ", metaAppID: "$(CUE_META_APP_ID)")
        #expect(configuration.tikTokClientKey == nil)
        #expect(configuration.tikTokRedirectURI == nil)
        #expect(configuration.metaAppID == nil)
        #expect(!configuration.isTikTokConfigured)
        #expect(!configuration.isInstagramConfigured)
    }

    @Test func tikTokNeedsBothTheClientKeyAndTheRedirectURI() {
        #expect(!ShareIntegrationConfiguration(tikTokClientKey: "key").isTikTokConfigured)
        #expect(!ShareIntegrationConfiguration(tikTokRedirectURI: "https://cue.example/tiktok").isTikTokConfigured)
        #expect(ShareIntegrationConfiguration(tikTokClientKey: "key", tikTokRedirectURI: "https://cue.example/tiktok").isTikTokConfigured)
    }

    @Test func theShippedBundleHasTheMetaAppID() {
        let configuration = ShareIntegrationConfiguration.fromBundle()
        #expect(configuration.metaAppID == "1440795130983564")
        #if DEBUG
        #expect(configuration.isTikTokConfigured)
        #else
        #expect(!configuration.isTikTokConfigured)
        #endif
    }
}
