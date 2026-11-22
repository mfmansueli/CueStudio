//
//  ProfileAvatar.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// The creator's picture (9.1) in a spaceship's window (owner's pick A, 22/11/2026): a squircle, so the square photo loses less than in a
/// circle, with a sheen across the glass and a thin edge inside. Their photo when they chose one, otherwise the initial on violet going to
/// indigo, or, while there is no name, the astronaut floating in the window (`AstronautMark`).
struct ProfileAvatar: View {
    let profile: CreatorProfile
    var photoData: Data?
    let size: CGFloat

    init(profile: CreatorProfile, size: CGFloat) {
        self.profile = profile
        photoData = profile.photoData
        self.size = size
    }

    /// The avatar of an unsaved draft: its photo and its name.
    init(draft: ProfileDraft, size: CGFloat) {
        profile = CreatorProfile(name: draft.name)
        photoData = draft.photoData
        self.size = size
    }

    var body: some View {
        Group {
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Palette.Universe.avatarLight, Palette.Universe.avatarDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                    if let initial {
                        Text(initial)
                            .font(.fixed(size * 0.47, weight: .semibold))
                            .foregroundStyle(.white)
                    } else {
                        // No name yet: an astronaut, the creator-to-be of an empty universe, its shoulders at the foot of the window.
                        AstronautMark()
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .overlay { glass }
        .clipShape(Self.window(size))
        .accessibilityHidden(true)
    }

    /// The window's corners: 21 pt on the Profile's 72 pt avatar, in the same proportion at any size.
    static func cornerRadius(for size: CGFloat) -> CGFloat { size * 21 / 72 }

    static func window(_ size: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius(for: size), style: .continuous)
    }

    /// The light on the glass, from the top left corner to a little before the middle, and the thin edge inside the frame.
    private var glass: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Palette.Universe.windowSheen, location: 0),
                    .init(color: Palette.Universe.windowSheen.opacity(0.27), location: 0.3),
                    .init(color: Palette.Universe.windowSheen.opacity(0), location: 0.46),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Self.window(size).strokeBorder(Palette.Universe.windowEdge, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    /// The first letter of the name (the board's "M"); nil without a name.
    private var initial: String? {
        profile.name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() }
    }
}
