//
//  CueStudioApp.swift
//  Cue Studio
//

import AppIntents
import SwiftUI
import TipKit
import UIKit
import UserNotifications

@main
struct CueStudioApp: App {
    /// The app session's services. Created here, before any scene, because Siri and Shortcuts can
    /// ask for scripts (App Intents) without the UI ever appearing. None while the app only hosts the unit tests.
    @State private var services: AppServices?
    /// UI tests: nothing animates (`-uiTestFastAnimations`).
    private var animationsOff = false
    /// UI tests: Differentiate Without Color reads as on (`-uiTestDifferentiateWithoutColor`).
    private var differentiatesWithoutColor = false

    init() {
        TelemetryManager.start()
        CueStudioFont.registerFonts()
        // Hosting the unit tests: an empty window (some tests put a view in it), nothing loaded, nothing drawing.
        guard !TestHost.isHostingUnitTests else { return }
        let options = LaunchOptions.fromProcess()
        #if DEBUG
        SimulatedSceneCapture.shared.start(arguments: ProcessInfo.processInfo.arguments)
        #endif
        // Before launch finishes, so a notification that opened Cue reaches the app (`NotificationRouter` holds it for `RootView`).
        UNUserNotificationCenter.current().delegate = NotificationCenterDelegate.shared
        let services = AppServices(options: options)
        services.load()
        // In-memory launches (UI tests) know none of the device's takes: they never clean.
        if !options.isInMemory { services.cleanUpStorage() }
        services.registerIntentDependencies()
        services.watch.activate()
        services.connectNotifications(tap: options.notificationTap, underStar: options.notificationTapUnderStar)
        Self.configureTips(inMemory: options.isInMemory)
        _services = State(initialValue: services)
        differentiatesWithoutColor = options.differentiatesWithoutColor
        if options.animationsOff {
            // Sheets, pushes and alerts appear at once; SwiftUI's own animations are off at the root (`body`).
            UIView.setAnimationsEnabled(false)
            animationsOff = true
        }
    }

    /// TipKit shows the My Cue Voice tip; the scheduler decides when (frequency is its own: one a day, three a week). UI tests start
    /// with an empty tip store, so an invalidated tip never carries over between runs.
    private static func configureTips(inMemory: Bool) {
        if inMemory { try? Tips.resetDatastore() }
        try? Tips.configure([.displayFrequency(.immediate)])
    }

    var body: some Scene {
        WindowGroup {
            if let services {
                RootView(services: services)
                    .environment(\.playsUniverseOpening, !animationsOff)
                    #if DEBUG
                    // Over the system's own value only when asked: the environment's settable twin of the read-only key (SwiftUICore),
                    // which every view that reads the setting and every sheet and cover inherit.
                    .transformEnvironment(\._accessibilityDifferentiateWithoutColor) { if differentiatesWithoutColor { $0 = true } }
                    #endif
                    .transaction { transaction in
                        guard animationsOff else { return }
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
            }
        }
        // The iPad's menu bar (nothing on the iPhone or a Mac: `KeyCommandRouting`).
        .commands { CueCommands() }
    }
}
