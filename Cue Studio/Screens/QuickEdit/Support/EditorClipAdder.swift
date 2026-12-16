//
//  EditorClipAdder.swift
//  Cue Studio
//

import SwiftUI
import UniformTypeIdentifiers

/// What the timeline's "+" opens over the editor: Cue's own recorder for one more clip (`RecorderForEdit`), or Files. Photos and the
/// creator's takes are in "Add photo or video" (`AddMediaSheet`).
struct EditorClipAdder: ViewModifier {
    let viewModel: QuickEditViewModel
    let services: AppServices
    let onRecorderGone: () -> Void

    func body(content: Content) -> some View {
        @Bindable var clips = viewModel.clips
        content
            .background {
                Color.clear
                    .fileImporter(isPresented: $clips.picksVideoFile, allowedContentTypes: [.movie]) { result in
                        guard case .success(let url) = result else { return }
                        Task { await viewModel.addVideoFile(at: url) }
                    }
            }
            .background {
                // The recorder decides what VoiceOver's escape does (never during a take).
                Color.clear.cueFullScreenCover(item: $clips.recorder, escape: .screenDecides) { launch in
                    PrompterView(launch: launch, services: services, forEdit: RecorderForEdit(
                        onTake: { take in Task { await viewModel.addRecorded(take) } },
                        onClose: { clips.recorder = nil },
                        onGone: {
                            onRecorderGone()
                            viewModel.recorderGone()
                        }
                    ))
                    .onAppear { clips.recorderHoldsCamera = true }
                    // The recorder's own type, not the editor's, which doesn't follow the iPhone's width.
                    .environment(\.typeFollowsScreenWidth, true)
                }
            }
    }
}
