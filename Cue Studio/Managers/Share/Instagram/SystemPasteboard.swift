//
//  SystemPasteboard.swift
//  Cue Studio
//

import UIKit

/// The clipboard Instagram reads a Reel from. Local only: the video never goes to the creator's other Apple devices through
/// Universal Clipboard (Handoff), and it expires on its own.
final class SystemPasteboard: PasteboardWriting {
    func setItems(_ items: [[String: Any]], expiresAt: Date) {
        UIPasteboard.general.setItems(items, options: [.expirationDate: expiresAt, .localOnly: true])
    }

    func clear() {
        UIPasteboard.general.items = []
    }
}
