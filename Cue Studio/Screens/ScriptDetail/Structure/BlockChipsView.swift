//
//  BlockChipsView.swift
//  Cue Studio
//

import SwiftUI

/// The script's structure at a glance: one chip per block with its read time. A chip takes the
/// reader to that block; the hook's turns orange when it runs long, with a ⚠ before its name and "Too long" to VoiceOver, so the warning
/// isn't the colour alone (yellow and orange are close in grey and to red-green colour blindness).
struct BlockChipsView: View {
    let summaries: [BlockSummary]
    let isSerious: Bool
    let hookRunsLong: Bool
    let onTap: (BlockSummary) -> Void

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(summaries) { summary in
                Button { onTap(summary) } label: { chip(summary) }
                    .buttonStyle(.cuePress)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(runsLong(summary) ? Text("Too long") : Text(verbatim: ""))
                    .accessibilityHint(Text("Shows this block in the script"))
                    .accessibilityIdentifier("detail.blockChip.\(summary.firstParagraph)")
            }
        }
    }

    /// The hook's chip, while the hook runs long.
    private func runsLong(_ summary: BlockSummary) -> Bool {
        summary.isOpening && !isSerious && hookRunsLong
    }

    private func chip(_ summary: BlockSummary) -> some View {
        let isHook = summary.isOpening && !isSerious
        let foreground: Color = isHook ? (hookRunsLong ? Palette.warnText : Palette.accText) : Palette.ink
        let background: Color = isHook ? (hookRunsLong ? Palette.warnSoft : Palette.accSoft) : Palette.fill
        return HStack(spacing: 6) {
            if runsLong(summary) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityHidden(true)
            }
            Text(summary.label)
                .textCase(.uppercase)
                .kerning(0.6)
            Text(DurationText.short(summary.seconds))
                .monospacedDigit()
        }
        .cueFont(.caption, weight: .semibold)
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(background, in: Capsule())
        .frame(minHeight: Metrics.hitTarget - 16)
        .contentShape(Capsule())
    }
}

#if DEBUG
#Preview {
    let structure = ScriptType.list.structure
    let blocks = ScriptBlocks.blocks(for: SampleScripts.morningHabits.text, structure: structure)
    BlockChipsView(summaries: ScriptBlocks.summaries(of: blocks), isSerious: false, hookRunsLong: true, onTap: { _ in })
        .padding()
        .background(Palette.surface)
}
#endif
