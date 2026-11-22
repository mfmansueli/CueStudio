//
//  ProfileIdentityContent.swift
//  Cue Studio
//

import SwiftUI

/// The Profile's first card (9.1; owner's redesign, 21/10/2026, kept short: "too much written"), on the solid surface of the others: the
/// photo in a spaceship's window framed by their universe's light, breathing; the name; "@handle · what you make", or, when there is neither, one yellow
/// invitation ("+ Add a username"), and a chevron at its end, as Your universe's below: the whole card opens Edit Profile (the owner took the
/// Edit button off, 30/10/2026). An empty profile (no name, username, photo or type) is the photo, "Your name" and "Set up your profile". The
/// long-press menu shows the same card.
struct ProfileIdentityContent: View {
    let profile: CreatorProfile
    var onEdit: () -> Void = {}

    @Environment(PersonalizationService.self) private var personalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let avatar: CGFloat = 72

    private var isEmpty: Bool {
        profile.name.trimmingCharacters(in: .whitespaces).isEmpty && profile.handle.isEmpty && profile.photoData == nil
            && profile.role == nil && profile.customRole == nil
    }

    private var creatorType: String? { profile.creatorTitle }

    /// At the accessibility text sizes the photo goes above the name: side by side, the name had room for a word.
    private var isStacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        VStack(spacing: 0) {
            layout {
                avatar
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: profile.displayName)
                        .cueFont(.title3, weight: .bold)
                        .foregroundStyle(isEmpty ? Palette.ink2 : Palette.ink)
                        .lineLimit(isStacked ? 2 : 1)
                    if !isEmpty {
                        if let subtitle {
                            // Two lines when one doesn't hold it ("@mayacooks · Criador de lifestyle" on an SE): never cut (owner, 02/11/2026).
                            Text(verbatim: subtitle).cueFont(.subheadline).foregroundStyle(Palette.ink2).lineLimit(isStacked ? 3 : 2)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if let invite {
                            Button(action: onEdit) {
                                Label(invite, systemImage: "plus").cueFont(.subheadline, weight: .semibold).foregroundStyle(Palette.accText)
                            }
                            .buttonStyle(.cuePress)
                            .padding(.top, 1)
                            .accessibilityIdentifier("profile.invite")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isEmpty && !isStacked { chevron }
            }
            .padding(.top, isEmpty ? 18 : 20)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            // Who this is, read as one: a tap anywhere here edits it.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Edits your name and username"))
            .accessibilityIdentifier("profile.creatorCard")
            .overlay(alignment: .topTrailing) { if !isEmpty && isStacked { chevron.padding(.top, 20).padding(.trailing, 16) } }
            if isEmpty {
                Button(action: onEdit) {
                    Label("Set up your profile", systemImage: "plus")
                        .cueFont(.body, weight: .semibold)
                        .foregroundStyle(Palette.accText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .frame(minHeight: 46)
                        .background(Palette.Settings.toolTileTop, in: Capsule())
                        .overlay(Capsule().strokeBorder(Palette.acc.opacity(0.45), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.cuePress)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .accessibilityIdentifier("profile.setUpButton")
            }
            Spacer().frame(height: 18)
        }
        .profileBlock()
    }

    // MARK: - Parts

    /// The window's frame, 3 pt outside the glass and with its corners: the ring of their universe's light.
    private var ring: RoundedRectangle {
        RoundedRectangle(cornerRadius: ProfileAvatar.cornerRadius(for: Self.avatar) + 3, style: .continuous)
    }

    /// The photo in a window framed by their universe's light, breathing slowly.
    private var avatar: some View {
        let glow = Color(hex: personalization.coreColor.glow.hex)
        return AmbientTimeline { ambient in
            let breath = reduceMotion ? 0.5 : (1 + sin(ambient.seconds / 3.6 * 2 * .pi)) / 2
            ProfileAvatar(profile: profile, size: Self.avatar)
                .padding(3)
                .overlay(ring.strokeBorder(isEmpty ? Palette.separator : glow, lineWidth: 2))
                .shadow(color: isEmpty ? .clear : glow.opacity(0.25 + 0.25 * breath), radius: 10 + 8 * breath)
        }
        .frame(width: Self.avatar + 6, height: Self.avatar + 6)
        .accessibilityHidden(true)
    }

    /// The card opens Edit Profile, as Your universe's chevron says of its card (`ProfileUniverseRow`).
    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .cueFont(.footnote, weight: .semibold)
            .foregroundStyle(Palette.ink3)
            .accessibilityHidden(true)
    }

    // MARK: - Words

    /// "@mayacooks · Lifestyle creator", what of the two there is.
    private var subtitle: String? {
        let parts = [profile.handle.isEmpty ? nil : "@\(profile.handle)", creatorType].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// With no "@handle · type" to show, an invitation to the username.
    private var invite: LocalizedStringKey? {
        profile.handle.isEmpty ? "Add a username" : nil
    }
}
