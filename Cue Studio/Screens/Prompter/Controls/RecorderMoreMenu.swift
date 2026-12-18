//
//  RecorderMoreMenu.swift
//  Cue Studio
//

import SwiftUI

/// The "•••" at the end of the capture row: Countdown (a small yellow badge on the button says
/// how long, when it is on) and Remote Control. "This take" opens from the camera pill ("1080P · 9:16 ›"),
/// where the question "why 1080p?" starts. The countdown can't change while it records or counts down; the remote can.
struct RecorderMoreMenu: View {
    let viewModel: PrompterViewModel

    @Environment(SessionSetupService.self) private var session

    var body: some View {
        let countdown = session.camera.countdown
        Menu {
            Picker(selection: countdownBinding) {
                ForEach(Countdown.allCases) { option in
                    Text(option.label).tag(option)
                }
            } label: {
                Label("Countdown", systemImage: "timer")
            }
            .disabled(!viewModel.canChangeSetup)
            Button { viewModel.openRemoteControl() } label: {
                Label("Remote Control", systemImage: "iphone.radiowaves.left.and.right")
            }
            .accessibilityIdentifier("prompter.moreRemote")
        } label: {
            Text("•••")
                .cueFont(15, weight: .bold)
                .tracking(1)
        }
        // Liquid Glass, like the round buttons beside it.
        .glassIconButton()
        .overlay(alignment: .topTrailing) {
            if countdown != .off {
                Text(countdown.shortLabel)
                    .monoFont(size: 9.5, weight: .heavy)
                    .foregroundStyle(Palette.accInk)
                    // One line at its own width: the overlay offers the round button's 44 pt, and at the accessibility sizes "3 giây" (vi)
                    // stood upright in it, a letter a line.
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .frame(minHeight: 16)
                    .background(Palette.acc, in: Capsule())
                    // A badge on a round button of fixed size: it follows the text size up to a point, then the menu's value says it.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .offset(x: 6, y: -4)
            }
        }
        .menuOrder(.fixed)
        .accessibilityLabel(Text("More"))
        .accessibilityValue(countdown == .off ? Text("") : Text(countdown.label))
        .accessibilityIdentifier("prompter.moreButton")
    }

    private var countdownBinding: Binding<Countdown> {
        Binding(get: { session.camera.countdown }, set: { session.camera.countdown = $0 })
    }
}
