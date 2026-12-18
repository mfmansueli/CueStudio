//
//  CameraBarShade.swift
//  Cue Studio
//

import SwiftUI

/// Behind the Selfie navigation bar, over the camera: the picture darkened under the bar and fading out below it, so the bar's glass and
/// the words on it read over the brightest scene, a white wall (`Palette.Camera.barShade`). Preview only: the recording keeps the
/// camera's image.
struct CameraBarShade: View {
    /// Where the bar ends, from the top of the screen.
    let barBottom: CGFloat

    /// How far below the bar the shade fades out.
    private static let fade: CGFloat = 32

    var body: some View {
        let solid = max(0, barBottom)
        let height = solid + Self.fade
        LinearGradient(
            stops: [
                .init(color: Palette.Camera.barShade, location: 0),
                .init(color: Palette.Camera.barShade, location: solid / height),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: height)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    CameraBarShade(barBottom: 106)
        .background(Color.white)
        .ignoresSafeArea()
}
#endif
