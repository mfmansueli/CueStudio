//
//  ShareRouteResolverTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@Suite("ShareRouteResolver")
struct ShareRouteResolverTests {
    private let configured = ShareIntegrationConfiguration(tikTokClientKey: "key", tikTokRedirectURI: "https://cue.example/tiktok", metaAppID: "123")
    private let empty = ShareIntegrationConfiguration()

    private func route(
        _ destination: ShareDestination, configuration: ShareIntegrationConfiguration? = nil, duration: TimeInterval = 30
    ) -> ShareRoute {
        ShareRouteResolver.route(for: destination, configuration: configuration ?? configured, duration: duration)
    }

    @Test func tikTokUsesShareKitOnlyWhenConfiguredAndTheVideoFits() {
        #expect(route(.tiktok) == .shareKit)
        #expect(route(.tiktok, configuration: empty) == .saveAndOpen)
        #expect(route(.tiktok, configuration: ShareIntegrationConfiguration(tikTokClientKey: "key")) == .saveAndOpen)
        #expect(route(.tiktok, duration: 2.5) == .saveAndOpen)
        #expect(route(.tiktok, duration: 601) == .saveAndOpen)
        #expect(route(.tiktok, duration: 600) == .shareKit)
    }

    @Test func reelsAndStoriesUseInstagramsHandOffWithinTheirOwnLimits() {
        #expect(route(.reels) == .instagramHandoff(.reels))
        #expect(route(.stories, duration: 15) == .instagramHandoff(.stories))
        // 30 s is fine for Reels, too long for Stories.
        #expect(route(.stories) == .saveAndOpen)
        #expect(route(.reels, duration: 60) == .instagramHandoff(.reels))
        #expect(route(.reels, duration: 61) == .saveAndOpen)
        #expect(route(.reels, duration: 2) == .saveAndOpen)
        #expect(route(.stories, duration: 20) == .instagramHandoff(.stories))
        #expect(route(.stories, duration: 21) == .saveAndOpen)
        // The same video, two surfaces, two answers.
        #expect(route(.reels, duration: 45) != route(.stories, duration: 45))
    }

    @Test func missingConfigurationFallsBackToSaveAndOpen() {
        #expect(route(.reels, configuration: empty) == .saveAndOpen)
        #expect(route(.stories, configuration: empty, duration: 15) == .saveAndOpen)
        #expect(route(.reels, configuration: ShareIntegrationConfiguration(metaAppID: "$(META_APP_ID)")) == .saveAndOpen)
    }

    @Test func youTubeUsesTheShareSheetAndLinkedInOnlySaves() {
        #expect(route(.youtube) == .activitySheet)
        #expect(route(.shorts) == .activitySheet)
        #expect(route(.linkedin) == .saveOnly)
    }

    @Test func onlySaveAndShareKitRoutesNeedACopyInPhotos() {
        #expect(ShareRoute.shareKit.needsPhotosCopy)
        #expect(ShareRoute.saveAndOpen.needsPhotosCopy)
        #expect(ShareRoute.saveOnly.needsPhotosCopy)
        #expect(!ShareRoute.activitySheet.needsPhotosCopy)
        #expect(!ShareRoute.instagramHandoff(.reels).needsPhotosCopy)
    }
}

/// When the integration switches are off, destinations use the system share sheet; individual routes can be enabled separately.
@Suite("ShareRouteResolver · phase A")
struct ShareRoutePhaseATests {
    private let off = ShareIntegrationConfiguration(
        tikTokClientKey: "key", tikTokRedirectURI: "https://cue.example/tiktok", metaAppID: "123", integrationsEnabled: false
    )

    @Test func everyNetworkUsesTheShareSheetWhenIntegrationsAreOff() {
        for destination in ShareDestination.allCases {
            #expect(ShareRouteResolver.route(for: destination, configuration: off, duration: 30) == .activitySheet, "\(destination)")
        }
    }

    @Test func theShippingConfigurationHasThemOff() {
        #expect(!ShareIntegrationConfiguration.integrationsEnabled)
        #expect(!ShareIntegrationConfiguration.fromBundle().integrationsEnabled)
    }

    @Test func validatedReelsCanShipWithoutEnablingTheOtherIntegrations() {
        let shipping = ShareIntegrationConfiguration(metaAppID: "123", integrationsEnabled: false, instagramReelsEnabled: true)
        #expect(ShareRouteResolver.route(for: .reels, configuration: shipping, duration: 15) == .instagramHandoff(.reels))
        #expect(ShareRouteResolver.route(for: .reels, configuration: shipping, duration: 61) == .activitySheet)
        for destination in [ShareDestination.tiktok, .stories, .youtube, .shorts, .linkedin] {
            #expect(ShareRouteResolver.route(for: destination, configuration: shipping, duration: 15) == .activitySheet)
        }
        let missingID = ShareIntegrationConfiguration(integrationsEnabled: false, instagramReelsEnabled: true)
        #expect(ShareRouteResolver.route(for: .reels, configuration: missingID, duration: 15) == .activitySheet)
    }

    /// Instagram empties the pasteboard as it reads the video, and Cue can't write the text back from the background once Instagram took a
    /// moment to ask "Allow Paste" (an iPhone 15 Pro, 21/11/2026): with post text to paste, Reels and Stories go through the share sheet, where
    /// the copied text stays and Paste works; without, the hand-off.
    @Test func postTextToPasteKeepsTheVideoOffInstagramsHandOff() {
        let test = ShareIntegrationConfiguration(metaAppID: "123", instagramOnly: true)
        #expect(ShareRouteResolver.route(for: .reels, configuration: test, duration: 15, hasPostText: true) == .activitySheet)
        #expect(ShareRouteResolver.route(for: .stories, configuration: test, duration: 15, hasPostText: true) == .activitySheet)
        #expect(ShareRouteResolver.route(for: .reels, configuration: test, duration: 15, hasPostText: false) == .instagramHandoff(.reels))
    }

    @Test func instagramDeviceTestLeavesOtherDestinationsOnTheShareSheet() {
        let test = ShareIntegrationConfiguration(metaAppID: "123", instagramOnly: true)
        #expect(ShareRouteResolver.route(for: .reels, configuration: test, duration: 15) == .instagramHandoff(.reels))
        #expect(ShareRouteResolver.route(for: .stories, configuration: test, duration: 15) == .instagramHandoff(.stories))
        for destination in [ShareDestination.tiktok, .youtube, .shorts, .linkedin] {
            #expect(ShareRouteResolver.route(for: destination, configuration: test, duration: 15) == .activitySheet)
        }
    }

    @Test func tikTokDeviceTestLeavesUnvalidatedDestinationsOnTheShareSheet() {
        let test = ShareIntegrationConfiguration(
            tikTokClientKey: "key", tikTokRedirectURI: "https://cue.example/tiktok", metaAppID: "123",
            tikTokOnly: true, instagramReelsEnabled: true
        )
        #expect(ShareRouteResolver.route(for: .tiktok, configuration: test, duration: 15) == .shareKit)
        #expect(ShareRouteResolver.route(for: .reels, configuration: test, duration: 15) == .instagramHandoff(.reels))
        for destination in [ShareDestination.stories, .youtube, .shorts, .linkedin] {
            #expect(ShareRouteResolver.route(for: destination, configuration: test, duration: 15) == .activitySheet)
        }
    }
}
