//
//  TakeReviewViewModel+SaveTake.swift
//  Cue Studio
//

import SwiftUI

extension TakeReviewViewModel {
    /// Save take, on a part of a video whose parts are apart: the take as it was recorded goes to Photos, a copy to keep. It is not the video
    /// (that is the edit that puts the parts together), so it never counts as an export, never marks the take shared and never celebrates
    /// (decision A, 17/12/2026): the camera, the parts' reminder and the free exports stay as they were. Save's ✓ says it arrived.
    func saveTake() async {
        guard let take, runningAction == nil else { return }
        runningAction = .save
        defer { runningAction = nil }
        do {
            _ = try await photos.saveVideo(at: takes.videoURL(for: take))
            photosDenied = false
            savesToPhotos += 1
            AccessibilityNotification.Announcement(String(localized: "Saved to Photos")).post()
        } catch PhotoLibraryError.notAuthorized {
            photosDenied = true
        } catch {
            toast.show(String(localized: "Couldn't save the take · Try again"), kind: .problem)
        }
    }
}
