//
//  ScriptDetailView.swift
//  Cue Studio
//

import SwiftUI

struct ScriptDetailView: View {
    @State private var viewModel: ScriptDetailViewModel

    @Environment(ScriptLibraryService.self) private var library
    @Environment(PresentationService.self) private var presentation
    @Environment(ToastService.self) private var toast
    @Environment(NotificationService.self) private var notifications
    @Environment(TakeLibraryService.self) private var takes
    @Environment(\.dismiss) private var dismiss
    /// The window's undo history: a tool's rewrite is a step of it (`ScriptDetailViewModel+RewriteUndo`).
    @Environment(\.undoManager) private var undoManager

    init(route: ScriptRoute, services: AppServices) {
        _viewModel = State(initialValue: ScriptDetailViewModel(
            scriptID: route.scriptID,
            startsEditing: route.startsEditing,
            writing: route.writing,
            revealPause: UIAccessibility.isReduceMotionEnabled ? .zero : services.scriptRevealPause,
            library: services.library,
            takes: services.takes,
            preferences: services.preferences,
            profile: services.profile,
            rules: services.rules,
            writer: services.writer,
            ultra: services.ultra,
            toast: services.toast,
            voiceQuestions: services.voiceQuestions,
            transition: services.ideaTransition,
            draftLearning: services.draftLearning,
            sharedTakeIDs: { [milestones = services.milestones] in milestones.sharedTakeIDs },
            systemLanguages: { [languages = services.languages] in languages.systemLanguages }
        ))
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Group {
            if let script = viewModel.script {
                ScriptPageView(
                    viewModel: viewModel,
                    script: script,
                    folders: library.folders,
                    actions: actions,
                    onRecord: { presentation.openPrompter(scriptID: script.id, mode: .selfie) },
                    onOpenTake: { presentation.openReview(of: $0) }
                )
            } else {
                ContentUnavailableView("This script was deleted", systemImage: "doc.text")
            }
        }
        .background(Palette.bg)
        .navigationBarTitleDisplayMode(.inline)
        // The system's own way for a pushed page to hide the tab bar: it goes and comes back with the push and the pop (and follows a
        // back swipe), so Scripts comes back whole. Through `hidesCueTabBar` it only came back after the page had gone, and the dock
        // and the bar jumped as it did (the owner saw it on Back and on the star's Cancel, 20/10/2026).
        .toolbarVisibility(.hidden, for: .tabBar)
        .task { viewModel.beginWritingIfNeeded() }
        // A tool's result that arrives once the page is gone names the script it was for (`sayResult`).
        .onAppear {
            viewModel.isOnScreen = true
            viewModel.undoManager = undoManager
        }
        .onChange(of: undoManager) { _, manager in viewModel.undoManager = manager }
        .onDisappear {
            viewModel.isOnScreen = false
            // ⌘Z elsewhere never changes this script out of sight.
            viewModel.forgetRewrite()
        }
        .onDisappear(perform: offerReminderInvite)
        .alert("New folder", isPresented: $viewModel.isNamingFolder) {
            TextField("Folder name", text: $viewModel.newFolderName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { viewModel.confirmNewFolder() }
        }
        .cueSheet(item: $viewModel.sheet) { sheet in
            switch sheet {
            case .destination:
                DestinationSheet(current: viewModel.script?.platform ?? .tiktok) { viewModel.setPlatform($0) }
            case .hooks:
                HooksSheet(
                    currentHook: viewModel.currentHook,
                    options: viewModel.hookOptions,
                    language: viewModel.paceLanguage,
                    isLoading: viewModel.isLoadingHooks,
                    onPick: { viewModel.replaceHook(with: $0) },
                    onMore: { Task { await viewModel.showMoreHooks() } }
                )
            case .improve:
                ImproveScriptSheet(viewModel: viewModel)
            case .details:
                ScriptDetailsSheet(viewModel: viewModel)
            case .scriptType:
                ScriptTypeSheet(current: viewModel.script?.type) { viewModel.setType($0) }
            case .reminder:
                if let script = viewModel.script {
                    ReminderSheet(subject: .script(script.id), title: script.displayTitle) { ReminderFeedback.show($0, toast: toast) }
                }
            }
        }
    }

    /// Leaving a finished script without recording it: the second invitation to allow notifications (only after a "Not now", 14 days on).
    /// Only when the creator leaves the page itself (Back, the swipe): switching tabs, the teleprompter or a sheet keep it under them, and
    /// never bring the invitation over another screen. Looked at again just before it shows: the script still there, still finished,
    /// still without a take, and Scripts' list in front.
    private func offerReminderInvite() {
        guard let script = viewModel.script, isReadyWithoutTake(script.id), leftThePage(script.id) else { return }
        let scriptID = script.id
        let (notifications, presentation, hasRecorded) = (notifications, presentation, !takes.takes.isEmpty)
        Task {
            guard let reason = await notifications.invite(.readyScript, hasRecorded: hasRecorded),
                  presentation.sheet == nil, presentation.prompter == nil, isReadyWithoutTake(scriptID), leftThePage(scriptID) else { return }
            presentation.present(.notificationInvite(reason, scriptID: scriptID))
        }
    }

    private func isReadyWithoutTake(_ scriptID: UUID) -> Bool {
        guard let script = library.script(id: scriptID) else { return false }
        return script.isFinished && takes.takes(for: scriptID).isEmpty
    }

    /// The page was popped: Scripts is in front and the page is no longer on its stack.
    private func leftThePage(_ scriptID: UUID) -> Bool {
        presentation.selectedTab == .scripts && !presentation.scriptsPath.contains { $0.scriptID == scriptID }
    }

    private var actions: ScriptActions {
        ScriptActions(
            record: { presentation.openPrompter(scriptID: $0.id, mode: .selfie) },
            studio: { presentation.openPrompter(scriptID: $0.id, mode: .studio) },
            // The page is where the words are edited: its menu has no Edit.
            edit: { _ in },
            duplicate: { _ in viewModel.duplicate() },
            move: { viewModel.move(to: $1) },
            moveToNewFolder: { _ in viewModel.startNewFolder() },
            delete: { _ in
                viewModel.delete()
                dismiss()
            },
            makeVersion: { _, platform in Task { await viewModel.makeVersion(for: platform) } },
            setLanguage: { _, language in viewModel.setLanguage(language) }
        )
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ScriptDetailView(route: ScriptRoute(scriptID: SampleScripts.morningHabits.id), services: .preview)
    }
    .previewEnvironment()
}
#endif
