//
//  UltraConsentDetails.swift
//  Cue Studio
//

import SwiftUI

/// Everything Ultra AI sends, opened inside the permission card (`UltraConsentCard`): what goes, what never does, who receives it and what
/// it does with it, and the creator's control. The same facts as Settings › Privacy & AI data › What Ultra AI sends (`UltraPrivacyView`) and
/// the privacy policy's Ultra AI section; each sentence is checked against what the request carries (`UltraPayload`, `UltraFitRequest`,
/// `VoiceBriefBuilder.ultraProjection`) and what the server keeps (`server/functions`).
struct UltraConsentDetails: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            block("What is sent") {
                bullet("Your idea as you typed it, or your answers to a format.")
                bullet("The language, network, format and length.")
                bullet("Your My Cue Voice preferences: who you are, your audience and how you speak.")
                bullet("The inspiration the idea came from, and a sponsored script’s brand details and the words you ask it to say.")
                bullet("The draft between writing steps, to polish it and fit it to length.")
            }
            block("Never sent") {
                bullet("Your name or username.")
                bullet("Your writing samples and imported excerpts.")
                bullet("Your other scripts.")
                bullet("Your videos, audio and photos.")
            }
            block("Who receives it") {
                paragraph(Text(
                    "Your request goes through Cue’s server, which keeps no text, to Anthropic, PBC, which runs the AI model and sends the script back. Anthropic doesn’t use it to train its models and deletes it within 30 days (up to 2 years if its safety systems flag a request)."
                ))
            }
            block("You’re in control") {
                paragraph(Text(control))
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
        .accessibilityIdentifier("ultra.consent.details")
    }

    /// The limits and the way out, naming the switch's place as Settings names its screens.
    private var control: String {
        let place = "\(String(localized: "Settings")) › \(String(localized: "Privacy & AI data"))"
        return String(localized: "Up to 3 requests per script, never in the background. Turn Ultra AI off any time in \(place), and nothing more is sent.")
    }

    private func block(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .cueFont(14, weight: .semibold)
                .foregroundStyle(Palette.aiText)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One item of a list: a dot and the words, read by VoiceOver as the words alone.
    private func bullet(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "•").accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .cueFont(14)
        .foregroundStyle(Palette.inkSoft)
        .accessibilityElement(children: .combine)
    }

    private func paragraph(_ text: Text) -> some View {
        text
            .cueFont(14)
            .foregroundStyle(Palette.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }
}
