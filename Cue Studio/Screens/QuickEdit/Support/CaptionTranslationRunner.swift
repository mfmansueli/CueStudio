//
//  CaptionTranslationRunner.swift
//  Cue Studio
//

import SwiftUI
import Translation

/// Runs the captions' translations for the whole editor (picked in Captions or in the Translate
/// sheet): the system's translation task gets a changed configuration for each request
/// (`TranslationTaskRun`), so the same pair can be asked again, and asks before downloading a
/// language. Stop takes the configuration away, which cancels it.
struct CaptionTranslationRunner: ViewModifier {
    let viewModel: QuickEditViewModel

    @State private var run = TranslationTaskRun()

    func body(content: Content) -> some View {
        content
            .translationTask(run.configuration) { session in
                guard !Task.isCancelled, let request = viewModel.captions.translationRequest else { return }
                await viewModel.captions.performTranslation(request, with: AppleTranslationSession(session))
            }
            .onChange(of: viewModel.captions.translationRequest) { _, request in
                run.ask(for: request)
            }
    }
}
