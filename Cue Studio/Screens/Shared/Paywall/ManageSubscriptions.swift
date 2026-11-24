//
//  ManageSubscriptions.swift
//  Cue Studio
//

import StoreKit
import SwiftUI

/// Apple's Manage Subscriptions, where a subscriber changes or cancels Pro (Settings › Cue Pro, Profile › Plan › Manage): StoreKit's
/// sheet on the iPhone and the iPad. On a Mac, where Cue runs as an iPad app, Apple asks apps not to show that sheet
/// (`showManageSubscriptions(in:)`: "if isiOSAppOnMac is true, avoid showing the user interface for this feature"), so there the App
/// Store's subscriptions page opens instead.
struct ManageSubscriptions: ViewModifier {
    @Binding var isPresented: Bool

    @Environment(\.openURL) private var openURL

    /// The App Store's subscriptions page, for the account signed in on the Mac.
    static let macURL = URL(string: "https://apps.apple.com/account/subscriptions")

    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.isiOSAppOnMac {
            content.onChange(of: isPresented) { _, shows in
                guard shows else { return }
                isPresented = false
                if let url = Self.macURL { openURL(url) }
            }
        } else {
            content.manageSubscriptionsSheet(isPresented: $isPresented)
        }
    }
}

extension View {
    /// Manage Subscriptions: StoreKit's sheet, or the App Store's page on a Mac (`ManageSubscriptions`).
    func cueManageSubscriptions(isPresented: Binding<Bool>) -> some View {
        modifier(ManageSubscriptions(isPresented: isPresented))
    }
}
