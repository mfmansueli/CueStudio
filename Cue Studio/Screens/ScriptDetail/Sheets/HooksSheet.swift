//
//  HooksSheet.swift
//  Cue Studio
//

import SwiftUI

/// Swap the opening line for a stronger hook: written by the model for this script when Apple
/// Intelligence is on, otherwise the format's own ideas.
struct HooksSheet: View {
    let currentHook: String
    let options: [String]
    /// The script's language, whose pace times each hook (`ReadTime.pace(for:)`).
    var language: CueLanguage?
    /// The model is writing new options.
    var isLoading = false
    let onPick: (String) -> Void
    let onMore: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SheetHeader(
                    title: String(localized: "Pick a new hook"),
                    subtitle: String(localized: "Viewers decide in the first 3 seconds.")
                )
                .padding(.bottom, 4)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Current")
                        Spacer()
                        Text("~\(DurationText.short(ReadTime.seconds(for: currentHook, language: language)))")
                            .foregroundStyle(Palette.warnText)
                    }
                    .cueFont(.caption2, weight: .bold)
                    .textCase(.uppercase)
                    .kerning(0.8)
                    .foregroundStyle(Palette.ink2)
                    Text(currentHook.isEmpty ? String(localized: "No opening line yet") : CueParser.stripCues(currentHook))
                        .cueFont(.subheadline)
                        .foregroundStyle(Palette.inkSoft)
                }
                .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Palette.ink.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView().tint(Palette.accText)
                        Text("Drafting hooks…")
                            .cueFont(.subheadline)
                            .foregroundStyle(Palette.accText)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .background(Palette.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                } else {
                    GroupedCard(background: Palette.surface2, radius: 22) {
                        ForEach(options, id: \.self) { hook in
                            Button { onPick(hook) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(CueParser.stripCues(hook))
                                        .cueFont(.body, weight: .medium)
                                        .foregroundStyle(Palette.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text("~\(DurationText.short(ReadTime.seconds(for: hook, language: language)))")
                                        .cueFont(.footnote, weight: .semibold).monospacedDigit()
                                        .foregroundStyle(Palette.accText)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("hooks.option")
                        }
                    }
                }
                Button(action: onMore) {
                    Label("More options", systemImage: "sparkles")
                        .foregroundStyle(Palette.accText)
                }
                .buttonStyle(.cueOutline())
                .disabled(isLoading)
                .padding(.top, 2)
                .accessibilityIdentifier("hooks.moreButton")
            }
            .padding(EdgeInsets(top: 20, leading: Metrics.gutter, bottom: 24, trailing: Metrics.gutter))
        }
        .cueSheetChrome()
        .presentationDetents([.medium, .large])
    }
}

#if DEBUG
#Preview {
    Color.black.cueSheet(isPresented: .constant(true)) {
        HooksSheet(
            currentHook: "Okay, real talk. [pause] Three tiny habits completely changed my mornings.",
            options: ScriptStructure.generic.hooks.prefix(3).map { $0 },
            onPick: { _ in }, onMore: {}
        )
    }
}
#endif
