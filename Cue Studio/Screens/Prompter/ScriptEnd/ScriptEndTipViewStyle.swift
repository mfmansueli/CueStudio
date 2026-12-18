//
//  ScriptEndTipViewStyle.swift
//  Cue Studio
//

import SwiftUI
import TipKit

/// `ScriptEndTip` in Cue's one tip form (`TipCard`), compact, with ★ (Cue guiding): a tap on it opens Camera settings at the switch,
/// its ✕ closes it for good.
struct ScriptEndTipViewStyle: TipViewStyle {
    let onOpen: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        TipCard(
            sign: .guide, title: configuration.title ?? Text(verbatim: ""), message: configuration.message, onOpen: onOpen,
            identifierPrefix: "scriptEnd.tip", onClose: { configuration.tip.invalidate(reason: .tipClosed) }
        )
    }
}
