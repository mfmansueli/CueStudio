//
//  ScriptEndLine.swift
//  Cue Studio
//

import SwiftUI

/// The recording card's line while "Stop when script ends" counts down (`ScriptEndCountdown`), in the place and look of the paused text's
/// line: "Script finished · stopping in 5 · tap to keep recording". A tap on it keeps the take recording. The number rolls down; with
/// Reduce Motion it just changes.
struct ScriptEndLine: View {
    let seconds: Int
    let onKeep: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onKeep) {
            Text("Script finished · stopping in \(seconds) · tap to keep recording")
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: seconds)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("prompter.scriptEndLine")
    }
}
