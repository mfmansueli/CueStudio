//
//  VoiceChapter.swift
//  Cue Studio
//

import SwiftUI

/// Chapter 4, 1.5: "Let the text follow your voice." The microphone (with Speech, which Voice Following listens through) and the camera,
/// asked for in the story, one row each: a row
/// the creator has not answered says "Allow" (the next one in yellow) and asks the system; one they refused says "Off · Turn on" and opens
/// Settings (the system doesn't ask twice); **Continue** asks for what is left. The flight never stops for a refusal. The art at the top
/// (`VoicePermissionsArt`) lights the camera's lens when the camera is allowed.
struct VoiceChapter: View {
    let model: OnboardingViewModel
    let onDone: () -> Void
    /// UI tests taking pictures: the art stands still at this second of the board's timeline (the board allows the camera at 4.4 s).
    var frozenAt: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// When the camera became allowed (long ago if it already was), for the art's unlock.
    @State private var cameraAllowedAt: Date?

    var body: some View {
        MotionScreen(hold: 0.01, loops: true, frozenAt: frozenAt) { time in
            content(time)
        }
        .onAppear { if model.camera == .allowed, cameraAllowedAt == nil { cameraAllowedAt = .distantPast } }
        .onChange(of: model.camera) { _, state in
            if state == .allowed, cameraAllowedAt == nil { cameraAllowedAt = .now }
        }
        // Back from Settings, where something may have been turned on.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshPermissions() }
        }
        .animation(.easeOut(duration: 0.25), value: model.hasDenied)
    }

    private func unlockAge(_ time: MotionTime) -> Double? {
        // A picture of the board at a second shows the unlock whatever the camera's real state.
        if let frozenAt { return frozenAt >= 3.7 ? frozenAt - 3.7 : nil }
        guard model.camera == .allowed else { return nil }
        return cameraAllowedAt.map { reduceMotion ? 99 : time.now.timeIntervalSince($0) }
    }

    private func content(_ time: MotionTime) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                // At the accessibility text sizes the art, the words and the two rows scroll, and Continue stays at the bottom, in reach.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        story(time)
                        Spacer(minLength: 0).frame(height: 24)
                        permissions
                    }
                    .padding(.bottom, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                story(time)
                Spacer(minLength: 24)
                permissions
                Spacer(minLength: 12)
            }
            continueButton
        }
    }

    /// The art and the heading.
    @ViewBuilder
    private func story(_ time: MotionTime) -> some View {
        VoicePermissionsArt(unlockAge: unlockAge(time), time: reduceMotion ? 0 : time.ambient)
            .frame(maxWidth: .infinity)
            .ignoresSafeArea(edges: .horizontal)
        OnboardingHeading(
            label: OnboardingStep.voice.chapterLabel, title: Self.twoLines(String(localized: "Let the text follow your voice.")),
            subtitle: String(localized: "The microphone lets the teleprompter follow your words, on this iPhone. The camera shows you while you read."),
            poses: [MotionPose(), MotionPose(), MotionPose()]
        )
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }

    /// The two rows and the line under them.
    @ViewBuilder
    private var permissions: some View {
        rows
            .padding(.horizontal, 16)
        footnote
            .cueFont(12.5)
            .foregroundStyle(Palette.ink2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.top, 19)
    }

    private var continueButton: some View {
        OnboardingPrimaryButton(
            title: String(localized: "Continue"), isEnabled: !model.isAskingPermissions,
            identifier: "onboarding.continue"
        ) {
            Task {
                if !model.hasAnsweredEverything { await model.askPermissions() }
                try? await Task.sleep(for: .milliseconds(600))
                onDone()
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    /// The board sets the title as two lines, one sentence each; the first sentence's end ends the line (in any language's full stop).
    private static func twoLines(_ title: String) -> String {
        for stop in [". ", "。", "। ", "؟ ", "! ", "? "] {
            guard let range = title.range(of: stop), range.upperBound < title.endIndex else { continue }
            return title.replacingCharacters(in: range, with: stop.trimmingCharacters(in: .whitespaces) + "\n")
        }
        return title
    }

    private var rows: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 0) {
            row(
                Permission(
                    symbol: "mic", title: String(localized: "Microphone"), detail: String(localized: "So the teleprompter follows your voice"),
                    tint: Palette.accText, identifier: "microphone", pane: .microphone
                ),
                state: model.microphone, isNext: model.microphone == .notAsked
            ) { Task { await model.askMicrophone() } }
            Divider().overlay(Palette.separator)
            row(
                Permission(
                    symbol: "camera", title: String(localized: "Camera"), detail: String(localized: "So you can see yourself while you read"),
                    tint: Palette.aiText, identifier: "camera", pane: .camera
                ),
                state: model.camera, isNext: model.microphone != .notAsked && model.camera == .notAsked
            ) { Task { await model.askCamera() } }
        }
        .background(Palette.surface, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Palette.separator, lineWidth: 0.5))
    }

    /// Reassurance first; if something was refused, the way on: the practice still works (without the microphone the text scrolls at a steady
    /// pace instead of following the voice), and Settings is where it changes.
    @ViewBuilder
    private var footnote: some View {
        if model.hasDenied {
            Text(deniedNote)
                .accessibilityIdentifier("onboarding.permission.deniedNote")
        } else {
            Text("Cue only records when you tap Record.")
        }
    }

    private var deniedNote: String {
        switch (model.microphone == .denied, model.camera == .denied) {
        case (true, true):
            String(localized: "No problem, you can still practice. The text will scroll at a steady pace. Turn them on in Settings to follow your voice and record.")
        case (true, false):
            String(localized: "No problem, you can still practice. The text will scroll at a steady pace. Turn on the microphone in Settings to follow your voice.")
        default:
            String(localized: "No problem, you can still practice. Turn on the camera in Settings when you want to record.")
        }
    }

    /// What a row says about its permission.
    private struct Permission {
        let symbol: String
        let title: String
        let detail: String
        let tint: Color
        let identifier: String
        /// Where its switch is once refused (System Settings on a Mac).
        let pane: SettingsPane
    }

    @ViewBuilder
    private func row(_ permission: Permission, state: PermissionState, isNext: Bool, ask: @escaping () -> Void) -> some View {
        let identifier = permission.identifier
        let content = HStack(spacing: 12) {
            Image(systemName: permission.symbol)
                .font(.fixed(16, weight: .semibold))
                .foregroundStyle(permission.tint)
                .frame(width: 36, height: 36)
                .background(
                    permission.tint.opacity(permission.identifier == "camera" ? 0.18 : 0.14),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            if dynamicTypeSize.isAccessibilitySize {
                // The words have the row's width; what to do goes under them.
                VStack(alignment: .leading, spacing: 8) {
                    permissionWords(permission)
                    stateBadge(state, isNext: isNext, isFollowUp: permission.identifier == "camera" && model.microphone != .notAsked)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                permissionWords(permission)
                Spacer(minLength: 8)
                stateBadge(state, isNext: isNext, isFollowUp: permission.identifier == "camera" && model.microphone != .notAsked)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 12 : 0)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        if state == .allowed {
            content
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("onboarding.permission.\(identifier)")
        } else {
            // Not answered: the system's prompt. Refused: the system won't ask twice, so Settings.
            Button {
                Haptics.selection()
                if state == .denied {
                    openURL.openAppSettings(permission.pane)
                } else {
                    ask()
                }
            } label: { content }
                .buttonStyle(.plain)
                .disabled(model.isAskingPermissions)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("onboarding.permission.\(identifier)")
        }
    }

    private func permissionWords(_ permission: Permission) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(permission.title).cueFont(16, weight: .semibold).foregroundStyle(Palette.ink)
            Text(permission.detail).cueFont(12.5).foregroundStyle(Palette.ink2)
        }
    }

    @ViewBuilder
    private func stateBadge(_ state: PermissionState, isNext: Bool, isFollowUp: Bool) -> some View {
        switch state {
        case .allowed:
            Text("✓ Allowed")
                .cueFont(12.5, weight: .semibold)
                .foregroundStyle(Palette.successText)
                .padding(.horizontal, 10).padding(.vertical, 4).frame(minHeight: 26)
                .background(Palette.success.opacity(0.16), in: Capsule())
                .transition(.scale(scale: 0.6).combined(with: .opacity))
        case .denied:
            HStack(spacing: 6) {
                Text("Off")
                Text(verbatim: "·").accessibilityHidden(true)
                Text("Turn on")
            }
            .cueFont(12.5, weight: .semibold)
            .foregroundStyle(Palette.warnText)
            .padding(.horizontal, 10).padding(.vertical, 4).frame(minHeight: 26)
            .background(Palette.warnSoft, in: Capsule())
        case .notAsked:
            // The board says "Next" on the step that follows an answered one, and "Allow" on the first.
            Text(isNext && isFollowUp ? String(inInterfaceLanguage: LocalizedStringResource(
                "step.next", defaultValue: "Next",
                comment: "Status of the step that comes next (not a button): the first voyage's step list and the onboarding permission pill."
            )) : String(localized: "Allow"))
                .cueFont(12.5, weight: .semibold)
                .foregroundStyle(isNext ? Palette.accText : Palette.ink2)
                .padding(.horizontal, 10).padding(.vertical, 4).frame(minHeight: 26)
                .overlay(Capsule().strokeBorder(isNext ? Palette.acc.opacity(0.6) : Palette.glassBorder, lineWidth: 1))
        }
    }
}
