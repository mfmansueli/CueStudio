//
//  ScriptStateStrip.swift
//  Cue Studio
//

import SwiftUI

/// The state strip under the title: "Draft" and "Ready to record" side by side (`DraftChoice`, `ReadyToggle`; one of the two is always
/// lit; a recorded script shows RECORDED instead), and beside RECORDED, in yellow, "Changed since the last take" once the words have moved
/// on from the newest take. Nothing else shares the row, so the pair always says its whole names (owner, 31/10/2026: the line of details and
/// "✦ Shape" squeezed it to "Ready to r…"; Shape is in the tools row, `ScriptToolsRow`). Light, with no box of its own, so it reads as
/// part of the page. The Record button is the page's own, at the bottom: one per screen. While the AI writes the strip is already there,
/// with Stop at its end: the pair takes its whole names first, and Stop the room left, its word where it fits and its symbol alone where
/// it doesn't (Portuguese's "Pronto para gravar" beside "Parar" on a 402 pt iPhone; Dutch; the smaller iPhones).
struct ScriptStateStrip: View {
    let strip: ScriptStrip
    /// The page has words: an empty one has nothing to make ready.
    var canBeReady = true
    /// The words have the keyboard: the light on "Ready to record" waits.
    var isTyping = false
    let onReady: (Bool) -> Void
    /// The AI is writing: Stop is at the end of the strip.
    var onStop: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At the accessibility text sizes what follows the switch goes under it, as the system's own rows do.
        ReflowStack(spacing: 10) {
            Group {
                if strip.showsReadySwitch {
                    ReflowStack(spacing: 8) {
                        DraftChoice(isOn: !strip.isReady) { onReady(false) }
                        ReadyToggle(
                            isOn: strip.isReady, isEnabled: canBeReady && onStop == nil, reminds: !isTyping, onChange: onReady
                        )
                    }
                } else {
                    StateChip(kind: .recorded)
                }
            }
            .layoutPriority(1)
            if let signal = strip.signal {
                Text(signal)
                    .cueFont(.subheadline)
                    .foregroundStyle(Palette.accText)
                    .layoutPriority(1)
                    .accessibilityIdentifier("page.strip.info")
            }
            if let onStop {
                // Pushed to the end by its own frame, not by a Spacer: the stack's spacing would come twice, on both sides of it.
                ViewThatFits(in: .horizontal) {
                    stopButton(onStop, compact: false)
                    stopButton(onStop, compact: true)
                }
                .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("page.strip")
    }

    /// "Stop" in its violet capsule; `compact`, the stop symbol alone in a 32 pt circle, its touch still 44 pt wide.
    private func stopButton(_ action: @escaping () -> Void, compact: Bool) -> some View {
        Button(action: action) {
            Group {
                if compact {
                    Image(systemName: "stop.fill")
                        .font(.fixed(11, weight: .bold))
                        .frame(width: 32, height: 32)
                } else {
                    Text("Stop")
                        .cueFont(14, weight: .semibold)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .frame(minHeight: 32)
                }
            }
            .foregroundStyle(Palette.aiTextStrong)
            .background(Palette.aiFill, in: Capsule())
            .frame(minWidth: compact ? Metrics.hitTarget : nil, minHeight: Metrics.hitTarget, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Stop"))
        .accessibilityIdentifier("page.stopButton")
    }
}
