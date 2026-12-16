//
//  SettingsRootRow.swift
//  Cue Studio
//

import StoreKit
import SwiftUI

/// The rows of the Settings root: the pages (Recording, Prompter, Remote…), Pro, and About.
struct SettingsRootRow: View {
    let entry: SettingsEntry
    let bindings: SettingsBindings

    @Environment(StoreManager.self) private var store
    @Environment(ToastService.self) private var toast
    @Environment(LanguageService.self) private var languages
    @Environment(RemoteControlService.self) private var remote
    @Environment(CreatorProfileService.self) private var profile
    @Environment(UsageQuotaService.self) private var quota
    @Environment(NotificationService.self) private var notifications
    @Environment(\.openURL) private var openURL
    @State private var redeemsCode = false

    @State private var paywall: PaywallContext?
    @State private var showsManageSubscription = false
    @AppStorage(DefaultsKey.personalizeSeen) private var personalizeSeen = false

    var body: some View {
        content
            .accessibilityIdentifier("settings.\(entry.rawValue)")
            .cueFullScreenCover(item: $paywall) { PaywallView(context: $0) }
    }

    @ViewBuilder
    private var content: some View {
        switch entry {
        case .recording:
            link(.recording, .recording, value: recordingValue)
        case .prompter:
            link(.prompter, .prompter, value: bindings.prompter.wrappedValue.scrollMode.shortLabel)
        case .remote:
            link(.remote, .remote, value: remoteValue)
        case .myCueVoice:
            link(.myCueVoice, .voice, value: "\(profile.profile.voiceStrength)%")
        case .personalize:
            // NEW until Personalize is opened once.
            link(.personalize, .personalize, badge: personalizeSeen ? nil : String(localized: "NEW"))
        case .languageRegion:
            link(.languageRegion, .language, value: languages.interfaceDisplayName)
        case .notifications:
            link(.notifications, .notifications, value: notificationsValue)
        case .privacy:
            link(.privacy, .privacy)
        case .cuePro:
            // A subscriber manages the plan (Apple's sheet, the App Store's page on a Mac, like the Profile's Manage ›); everyone else sees the plans.
            Button {
                if store.tier.isPro { showsManageSubscription = true } else { paywall = .profile }
            } label: {
                SettingsIconLabel(icon: .pro, title: entry.title, value: proValue)
            }
            .buttonStyle(.plain)
            .cueManageSubscriptions(isPresented: $showsManageSubscription)
        case .restorePurchases:
            Button {
                Task {
                    let outcome = await store.restore()
                    toast.show(outcome.message, kind: outcome.isRestored ? .done : .problem)
                }
            } label: {
                SettingsIconLabel(icon: .restore, title: entry.title, titleColor: Palette.accText)
            }
            .buttonStyle(.plain)
        case .redeemCode:
            // Apple's sheet for an offer code; the code's transaction comes back to the store (`redeemed`), like a purchase.
            Button { redeemsCode = true } label: {
                SettingsIconLabel(icon: .redeem, title: entry.title, titleColor: Palette.accText)
            }
            .buttonStyle(.plain)
            .offerCodeRedemption(options: [], isPresented: $redeemsCode) { result in Task { await store.redeemed(result) } }
        case .contactSupport:
            // An email to Appolium Labs (App Review Guideline 1.2); no mail app copies the address.
            Button { SupportMailOpener.open(SupportMail.contact(), with: openURL, toast: toast) } label: {
                SettingsIconLabel(icon: .support, title: entry.title)
            }
            .buttonStyle(.plain)
        case .privacyPolicy:
            if let url = AppLinks.privacyPolicy {
                Link(destination: url) {
                    SettingsIconLabel(icon: .policy, title: entry.title)
                }
            }
        case .termsOfUse:
            if let url = AppLinks.termsOfUse {
                Link(destination: url) {
                    SettingsIconLabel(icon: .terms, title: entry.title)
                }
            }
        case .acknowledgements:
            link(.acknowledgements, .acknowledgements)
        case .version:
            SettingsIconLabel(icon: .version, title: entry.title, value: Self.version)
        default:
            EmptyView()
        }
    }

    /// "Free · 4 left", "Pro", or "Until Mar 16" when Pro won't renew.
    private var proValue: String {
        guard let left = quota.exportsLeft(for: store.tier) else {
            return ProEnding.label(until: store.endDate) ?? String(localized: "Pro")
        }
        return String(localized: "Free · \(left) left")
    }

    /// "Off" when iOS doesn't allow Cue's notifications, else how many reminders are set.
    private var notificationsValue: String? {
        if notifications.authorization == .denied { return String(localized: "Off") }
        let count = notifications.upcomingReminders.count
        return count == 0 ? nil : String(localized: "Reminders: \(count)")
    }

    /// "Front · 1080p"
    private var recordingValue: String {
        let camera = bindings.camera.wrappedValue
        let lens = camera.lens.isFront ? String(localized: "Front") : String(localized: "Rear")
        return "\(lens) · \(camera.resolution.label)"
    }

    private var remoteValue: String {
        switch remote.state {
        case .off, .failed: String(localized: "Off")
        case .waiting, .searching: String(localized: "Waiting")
        case .connected: String(localized: "Connected")
        }
    }

    /// "1.0 (12)"
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func link(_ route: SettingsRoute, _ icon: SettingsIcon, value: String? = nil, badge: String? = nil) -> some View {
        NavigationLink(value: route) {
            SettingsIconLabel(icon: icon, title: entry.title, value: value, badge: badge)
        }
    }
}
