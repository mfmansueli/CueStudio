//
//  MyCueVoiceCard.swift
//  Cue Studio
//

import SwiftUI

/// 9.1 · My Cue Voice. Not set up: "Make scripts sound like you." and one yellow button that opens the four questions. Set up:
/// the meter ("WHAT CUE KNOWS" and "65%"), the next question (answer it here), and two buttons — **Edit voice** (the full page,
/// 9.3, where every answer is) and **✦ Preview** (a sample in the creator's voice). No list of the answers here (the owner, 22/11/2026:
/// cleaner; the creator type is already on the identity card above).
struct MyCueVoiceCard: View {
    /// The sheet over this card, if one is up: the question to open on, or none for the first.
    @Binding var setup: ProfileVoiceSetup?
    let onPreview: () -> Void

    @Environment(CreatorProfileService.self) private var profile
    @Environment(VoiceQuestionScheduler.self) private var scheduler
    @Environment(AIStatus.self) private var aiStatus
    @Environment(UltraScriptService.self) private var ultra
    @Environment(ScriptStarter.self) private var starter
    @State private var editing: VoiceEditorField?

    private var isSet: Bool { profile.profile.hasMinimumVoice }
    /// Apple Intelligence, or Ultra AI allowed: something puts the voice to work, so its next question and preview are worth showing.
    private var usesVoice: Bool { AIReach(aiStatus: aiStatus, ultra: ultra, starter: starter).usesVoice }

    var body: some View {
        Group {
            if isSet { setUpCard } else { newCard }
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .profileBlock(glow: RadialGradient(colors: [Palette.aiGlow, .clear], center: .topLeading, startRadius: 0, endRadius: 260))
        .cueSheet(item: $editing) { VoiceEditorSheet(field: $0) }
    }

    // MARK: - Not set up

    private var newCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Make scripts sound like you.")
                .cueFont(.title3, weight: .bold)
                .foregroundStyle(Palette.ink)
            Text("5 quick questions, about a minute. No typing needed.")
                .cueFont(.subheadline)
                .foregroundStyle(Palette.ink2)
            Button { setup = ProfileVoiceSetup(mode: .missing) } label: {
                Text("Set up My Cue Voice")
            }
            .buttonStyle(.cuePrimary())
            .padding(.top, 4)
            .accessibilityIdentifier("profile.setUpVoiceButton")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Set up

    private var setUpCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VoiceMeter(strength: profile.profile.voiceStrength)
            if usesVoice, let next = scheduler.remaining.first {
                nextQuestion(next)
            }
            HStack(spacing: 8) {
                NavigationLink { MyCueVoicePage() } label: {
                    Text("Edit voice")
                        .cueFont(14, weight: .semibold)
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Palette.fill, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile.editVoice")
                if usesVoice {
                    Button(action: onPreview) {
                        Text("✦ Preview")
                            .cueFont(14, weight: .semibold)
                            .foregroundStyle(Palette.aiTextStrong)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Palette.aiFill, in: Capsule())
                            .overlay(Capsule().strokeBorder(Palette.aiBorder, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.voicePreview")
                }
            }
        }
    }

    /// The next question in the queue, one line, answered in the editor of its field.
    private func nextQuestion(_ item: VoiceQuestion) -> some View {
        Button { editing = VoiceEditorField(item.field) } label: {
            HStack(spacing: 10) {
                Text(verbatim: "✦").foregroundStyle(Palette.aiText)
                Text(item.title)
                    .cueFont(14)
                    .foregroundStyle(Palette.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Answer")
                    .cueFont(14, weight: .semibold)
                    .foregroundStyle(Palette.accText)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Palette.bg.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile.voiceNext")
    }
}
