//
//  SupportMailOpener.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// Opens a `SupportMail` email in the creator's mail app; an iPhone with no mail app gets the address copied instead, and a toast that
/// says so, so the email can still be written from anywhere.
@MainActor
enum SupportMailOpener {
    static func open(_ url: URL?, with openURL: OpenURLAction, toast: ToastService) {
        guard let url else { return copyAddress(toast: toast) }
        openURL(url) { opened in
            if !opened { copyAddress(toast: toast) }
        }
    }

    private static func copyAddress(toast: ToastService) {
        UIPasteboard.general.string = SupportMail.address
        toast.show(String(localized: "Email address copied: \(SupportMail.address)"))
    }
}
