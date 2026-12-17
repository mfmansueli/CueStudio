//
//  DockIdleCaret.swift
//  Cue Studio
//

import SwiftUI

/// A caret blinking at the very start of the dock's idea, before the suggested idea or the placeholder, while the field rests (the owner,
/// 17/12/2026: many creators didn't see they could type there). It is the field's own cursor in look (2 pt wide, a line's height less a
/// point, the field's tint) and in place: a tap and the real cursor takes over at the same spot. Half a second on, half off, with a short fade;
/// steady under Reduce Motion and under UI tests (`DockWaveService.moves`). Hidden from VoiceOver: the field's hint says what to do.
struct DockIdleCaret: View {
    /// The height of a line of the field's text.
    let lineHeight: CGFloat

    @Environment(DockWaveService.self) private var wave
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the blinking starts: on, as the caret shows.
    @State private var start = Date.now

    /// Half a blink: on for this long, then off for as long (`CueMotion.Duration.caretBlink`).
    private static let half = CueMotion.Duration.caretBlink / 2

    var body: some View {
        Group {
            if wave.moves, !reduceMotion {
                TimelineView(.periodic(from: start, by: Self.half)) { context in
                    let isOn = Int(context.date.timeIntervalSince(start) / Self.half).isMultiple(of: 2)
                    caret
                        .opacity(isOn ? 1 : 0)
                        .animation(.easeInOut(duration: CueMotion.Duration.caretFade), value: isOn)
                }
            } else {
                caret
            }
        }
        .frame(height: lineHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var caret: some View {
        RoundedRectangle(cornerRadius: 1, style: .continuous)
            .fill(Palette.acc)
            .frame(width: 2, height: lineHeight - 1)
    }
}
