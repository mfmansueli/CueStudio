//
//  ProfileUniverseRow.swift
//  Cue Studio
//

import SwiftUI

/// 9.1 · "Your universe" (owner's redesign, 21/10/2026, kept short), on the solid surface of the other cards: the universe in small, live
/// (`ProfileMiniUniverse`: the core in the creator's light, a planet per network shared to), its title and one line ("2026 · 1 video",
/// `ProfileUniverseSummary`). Empty: "Your universe is waiting". A network shared to for the first time this year has its planet born on the
/// card the next time the Profile shows it, once (lines of light, owner 22/11/2026).
struct ProfileUniverseRow: View {
    let summary: ProfileUniverseSummary

    @Environment(PersonalizationService.self) private var personalization
    @Environment(MilestoneService.self) private var milestones
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.playsUniverseOpening) private var playsBirths
    @State private var births: [Platform: Date] = [:]
    @State private var isShown = false

    /// The new planets are born a moment after the Profile appears, so the eye is already on the card.
    private static let birthDelay = 0.4

    var body: some View {
        ReflowStack(spacing: 14) {
            ProfileMiniUniverse(core: personalization.coreColor, networks: summary.networks, births: births)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: summary.title)
                        .cueFont(.title3, weight: .bold)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: summary.detail)
                        .cueFont(.subheadline)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .cueFont(.footnote, weight: .semibold)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
        .profileBlock()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile.universeCard")
        .onAppear {
            isShown = true
            bearNewPlanets()
        }
        .onDisappear { isShown = false }
        .onChange(of: summary.networks) { if isShown { bearNewPlanets() } }
    }

    /// The networks the card has not shown yet are born now (with a soft tap), or simply appear with Reduce Motion; either way, only once.
    private func bearNewPlanets() {
        let seen = milestones.networksSeenOnProfile(year: summary.year)
        let new = summary.networks.filter { !seen.contains($0) }
        guard !new.isEmpty else { return }
        milestones.markNetworksSeenOnProfile(new, year: summary.year)
        guard playsBirths, !reduceMotion else { return }
        let start = Date.now.addingTimeInterval(Self.birthDelay)
        for platform in new { births[platform] = start }
        Task {
            try? await Task.sleep(for: .seconds(Self.birthDelay))
            Haptics.soft()
        }
    }
}
