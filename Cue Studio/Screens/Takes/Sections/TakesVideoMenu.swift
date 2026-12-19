//
//  TakesVideoMenu.swift
//  Cue Studio
//

import SwiftUI

/// Hold a video: Share, Edit, Retake, mark the best, Delete (at once, with Undo in the toast). With several takes and none picked, **Pick a
/// take** opens the pick, as its tag does: starring the newest unseen would leave the good one behind. A video in parts not put together has one way
/// in, Edit video (its review, where they are put together), "Record what's left" while something is missing, and no star of its own: each
/// part has its take.
struct TakesVideoMenu: View {
    let video: TakeVideo
    let viewModel: TakesViewModel
    @Binding var reminding: TakeVideo?

    var body: some View {
        if video.isApart {
            Button { viewModel.open(video) } label: { Label("Edit video", systemImage: "film.stack") }
            if video.offersRecordWhatsLeft {
                Button { viewModel.recordWhatsLeft(video) } label: { Label("Record what's left", systemImage: "record.circle") }
            }
            Button { reminding = video } label: { Label("Remind me…", systemImage: "bell") }
            Button(role: .destructive) { viewModel.delete(video) } label: { Label("Delete", systemImage: "trash") }
        } else {
            wholeVideoActions
        }
    }

    @ViewBuilder
    private var wholeVideoActions: some View {
        Button { viewModel.open(video, then: .share) } label: { Label("Share", systemImage: "square.and.arrow.up") }
        Button { viewModel.open(video, then: .edit) } label: { Label("Edit", systemImage: "pencil") }
        // An imported video has no script or camera to go back to (the review hides Retake too).
        if video.best?.isImported != true {
            Button { viewModel.retake(video) } label: { Label("Retake", systemImage: "arrow.counterclockwise") }
        }
        // Parts put together keep asking for what is still to record, and have no best take of their own.
        if video.offersRecordWhatsLeft {
            Button { viewModel.recordWhatsLeft(video) } label: { Label("Record what's left", systemImage: "record.circle") }
        }
        Button { reminding = video } label: { Label("Remind me…", systemImage: "bell") }
        if video.offersBest {
            if video.stage == .pick {
                Button { viewModel.step(video) } label: { Label("Pick a take", systemImage: "star") }
            } else {
                Button { viewModel.markBest(video) } label: {
                    if video.best?.isBest == true {
                        Label("Best take", systemImage: "star.fill")
                    } else {
                        Label("Mark as best", systemImage: "star")
                    }
                }
            }
        }
        Button(role: .destructive) { viewModel.delete(video) } label: { Label("Delete", systemImage: "trash") }
    }
}
