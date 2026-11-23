//
//  CleanUpCard.swift
//  Cue Studio
//

import SwiftUI

/// A pause, filler word or repeat in Clean up: how long and Remove or Keep on top, when and Listen under it. Tapping
/// the card switches Remove and Keep; the marked one is outlined in yellow. Two lines, so the whole card shows in the panel
/// with the length stepper above it, even on an iPhone SE.
struct CleanUpCard: View {
    let title: String
    let time: String
    let isMarked: Bool
    let isListening: Bool
    /// Reached from its mark on the timeline, or the last one tapped (canvas 2 M3): ringed in ink outside the card.
    var isHighlighted = false
    let identifier: String
    var width: CGFloat = 122
    let onToggle: () -> Void
    let onListen: () -> Void

    /// The Listen circle; its touch target is the full 44 pt around it.
    @ScaledMetric(relativeTo: .footnote) private var listenSize: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                    .font(.system(.title3, weight: .bold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                Text(isMarked ? String(localized: "Remove") : String(localized: "Keep"))
                    .font(.system(.caption, weight: .bold))
                    .foregroundStyle(isMarked ? Palette.accText : Palette.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            HStack(alignment: .center, spacing: 4) {
                Text(time)
                    .font(.system(.caption).monospacedDigit())
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                // Its place; the button itself lies over it, outside the card's one element.
                listenButton.hidden()
            }
        }
        // VoiceOver: the card is one button ("0.8s, 00:04.1", Remove or Keep) that switches them, not its words one by one and a clock
        // read digit by digit; Listen stays a button of its own.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title), \(time)"))
        .accessibilityValue(isMarked ? Text("Remove") : Text("Keep"))
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onToggle)
        .accessibilityAction(named: Text(isMarked ? "Keep" : "Remove"), onToggle)
        .accessibilityIdentifier(identifier)
        .overlay(alignment: .bottomTrailing) { listenButton }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: width, alignment: .leading)
        .editorCard(isMarked ? .marked : .plain)
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.editorCardRadius + 3, style: .continuous)
                .strokeBorder(isHighlighted ? Palette.ink : .clear, lineWidth: 2)
                .padding(-4)
        }
        .animation(.easeOut(duration: 0.2), value: isHighlighted)
        .animation(.easeOut(duration: 0.2), value: isMarked)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .accessibilityElement(children: .contain)
    }

    /// Plays the take around this moment without it; a speaker while it plays.
    private var listenButton: some View {
        let inset = max(0, (Metrics.hitTarget - listenSize) / 2)
        return Button(action: onListen) {
            Image(systemName: isListening ? "speaker.wave.2.fill" : "headphones")
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(isListening ? Palette.accInk : Palette.ink)
                .frame(width: listenSize, height: listenSize)
                .background(isListening ? Palette.acc : Palette.Slider.track, in: Circle())
                .contentTransition(.symbolEffect(.replace))
                // A 44 pt target without making the line taller.
                .padding(inset)
                .contentShape(Rectangle())
                .padding(-inset)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Listen"))
        .accessibilityValue(isListening ? Text("Playing…") : Text(""))
        .accessibilityIdentifier("\(identifier).listen")
    }
}
