//
//  TakesView.swift
//  Cue Studio
//

import PhotosUI
import SwiftUI

/// Every recording, one card or row per video (takes grouped by script and the network they were recorded for), in two halves (6.2): **To
/// finish**, by the moment each waits at, the nearest to being posted first (Ready to post, Editing, Put together, Pick a take; a few of each,
/// then "Show all N ›", and Waiting over a month closed at the end), and **Finished**, saved or shared, by the day it went out. The network
/// chips under the halves, a search pulled down from the top, a list by default or a 9:16 grid on request. "Import" brings a video from
/// Photos in to edit, shown as imported.
struct TakesView: View {
    @State private var viewModel: TakesViewModel
    @AppStorage(DefaultsKey.takesLayout) private var layoutValue: String?

    /// Every service, for the lifted card (`peek`), which the system draws outside this screen's hierarchy.
    private let services: AppServices

    @Environment(TakeLibraryService.self) private var takes
    @Environment(MilestoneService.self) private var milestones
    @Environment(ScriptLibraryService.self) private var library
    @Environment(PresentationService.self) private var presentation
    @Environment(FirstVoyageService.self) private var voyage
    @Environment(\.scenePhase) private var scenePhase
    /// "Remind me…" from a video's menu: a reminder for its best take.
    @State private var reminding: TakeVideo?
    /// The video picked in "Import video".
    @State private var importing: PhotosPickerItem?
    /// The platform row, folded into the chosen chip or open (`FilterFan`).
    @State private var filterFan = FilterFanState()
    /// The search field at the top of the list has the keyboard.
    @FocusState private var isSearchFocused: Bool
    /// The magnifier opened the search field; it goes again once it has neither the keyboard nor words.
    @State private var isSearchOpen = false
    /// The field takes the keyboard as it appears (the magnifier asked for it).
    @State private var focusesSearchOnAppear = false
    /// Bumped by the magnifier: the list goes back to its top, where the field is.
    @State private var searchRecall = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: TakesViewModel(
            takes: services.takes, drafts: services.drafts,
            presentation: services.presentation, toast: services.toast, onboarding: services.onboarding, guidance: services.guidance,
            library: services.library, finishes: services.finishes,
            layout: TakeLayout(kept: UserDefaults.standard.string(forKey: DefaultsKey.takesLayout))
        ))
    }

    /// Nothing else has Takes: no sheet, camera or other tab.
    private var isQuiet: Bool {
        presentation.sheet == nil && presentation.prompter == nil && presentation.selectedTab == .takes
    }

    private var layout: Binding<TakeLayout> {
        Binding(get: { viewModel.layout }, set: { viewModel.layout = $0; layoutValue = $0.rawValue })
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Group {
            if viewModel.isEmpty {
                emptyTakes
            } else {
                TakesCollection(
                    blocks: viewModel.blocks, layout: layout.wrappedValue, viewModel: viewModel, services: services,
                    fan: $filterFan, reminding: $reminding, toTop: searchRecall
                ) { header }
            }
        }
        .navigationDestination(item: $viewModel.focus) { focus in
            TakesFocusView(focus: focus, viewModel: viewModel, services: services, layout: layout.wrappedValue, reminding: $reminding)
        }
        // A video dragged in (from Files, Photos or the Finder beside Cue) comes in as "Import video" brings one.
        .dropHighlight(for: PickedMovie.self, isEnabled: isQuiet && !viewModel.isImporting) { movies in
            Task { await viewModel.importDropped(movies) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The first voyage's next step, 10 pt above the tab bar; the My Cue Voice question waits while it has one.
            VStack(spacing: 10) {
                VoyageFloatingTip(place: .takes, isQuiet: isQuiet && services.toast.message == nil)
                VoiceQuestionTipHost(place: .takes, isQuiet: isQuiet && voyage.floatingStep == nil)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .skyBackground()
        .navigationTitle("Takes")
        // At the accessibility sizes the title takes its own line under the bar: beside List | Grid, the magnifier and Import it had
        // no room left, and the longest names ("Takes" in German, "Çekimler") were cut or dropped (18/12/2026).
        .toolbarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .large : .inlineLarge)
        .toolbar {
            // The segmented control has its own track: no glass capsule of the bar's around it.
            if !viewModel.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { TakesLayoutToggle(layout: layout) }
                    .sharedBackgroundVisibility(.hidden)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                // The search's magnifier, as on Scripts (owner, 18/12/2026): the field opens at the top of the list with the keyboard.
                if !viewModel.isEmpty {
                    Button(action: openSearch) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Palette.aiTextStrong)
                    }
                    .accessibilityLabel(Text("Search"))
                    .accessibilityIdentifier("takes.searchButton")
                }
                // A video from Photos, to edit without recording it here first: beside List | Grid (owner, 17/12/2026).
                PhotosPicker(selection: $importing, matching: .videos, photoLibrary: .shared()) {
                    // The word, not the arrow into a tray: a creator read that symbol as saving, not as bringing a video in (16/12/2026).
                    Text("Import")
                }
                .accessibilityLabel("Import video")
                // Like a system bar button, the word stays at the bar's size and a long press shows it large: grown with the text, the
                // longest words ("Importieren", "İçe aktar") pushed the screen's title out at the accessibility sizes (18/12/2026).
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityShowsLargeContentViewer()
                // In the bar's ink like the app's other bar buttons, not the yellow of an action (owner, 30/10/2026).
                .tint(Palette.ink)
                .disabled(viewModel.isImporting)
                .accessibilityIdentifier("takes.importVideo")
            }
        }
        .onChange(of: isSearchFocused) {
            // Focused already: a field drawn again later doesn't take the keyboard back by itself.
            if isSearchFocused { focusesSearchOnAppear = false }
            closeSearchIfDone()
        }
        .onChange(of: viewModel.query) { closeSearchIfDone() }
        .onChange(of: importing) { _, item in
            guard let item else { return }
            importing = nil
            Task { await viewModel.importVideo(item) }
        }
        .onAppear { viewModel.refresh(); takeRequest(); takeLanding(); lightFirstStar() }
        .onChange(of: presentation.takesRequest) { _, _ in takeRequest() }
        .onChange(of: presentation.takesLanding) { _, _ in takeLanding() }
        // Back from the camera or a review, or on its tab again: the first star lights where the creator sees it.
        .onChange(of: isQuiet) { _, quiet in if quiet { lightFirstStar(); takeLanding() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refresh() }
        }
        .cueSheet(item: $reminding) { video in
            if let take = video.best {
                ReminderSheet(subject: .take(take.id), title: video.title) { ReminderFeedback.show($0, toast: services.toast) }
            }
        }
    }

    /// The first video's star, lit on its card once Takes is the screen in front: a soft tap, and VoiceOver hears it.
    private func lightFirstStar() {
        guard isQuiet, viewModel.lightFirstStar() else { return }
        Haptics.soft()
        AccessibilityNotification.Announcement(String(localized: "Your first video. Your first star.")).post()
    }

    /// The request "Your universe" left for Takes, taken once.
    private func takeRequest() {
        guard let request = presentation.takesRequest else { return }
        presentation.takesRequest = nil
        // Asked for by name: a star given before it no longer moves the list.
        if presentation.takesLanding?.isAfterStar == true { presentation.takesLanding = nil }
        let videos = UniverseVideo.resolve(
            records: milestones.records, takes: takes.takes, scripts: library.scripts, fallbackDate: milestones.firstShareDate ?? .now
        )
        viewModel.apply(request, sharedVideos: videos)
    }

    /// The video a reminder named, or the one just starred, taken once: its half, brought into view and lit (`TakesViewModel.land`). After
    /// the star, once the review has left: behind it, nobody would see the list move.
    private func takeLanding() {
        guard let landing = presentation.takesLanding, !landing.isAfterStar || isQuiet else { return }
        presentation.takesLanding = nil
        viewModel.land(landing)
    }

    /// The empty state (E): the mark, one line, one action and a way to a script.
    private var emptyTakes: some View {
        EmptyState(
            icon: .takes, title: "No takes yet", message: "Record a script. Every take lands here.", actionTitle: "Record",
            actionDot: Palette.record, action: { presentation.present(.startRecording) },
            linkTitle: "Pick a script ›", link: { presentation.selectedTab = .scripts },
            accessibilityPrefix: "takes.empty"
        )
        .frame(maxHeight: .infinity)
    }

    // MARK: - Search

    /// The search field is in the list: opened by the magnifier, or still holding words.
    private var showsSearch: Bool { isSearchOpen || !viewModel.query.isEmpty }

    /// The magnifier, as on Scripts: opens the field at the top of the list with the keyboard (or gives an open one the keyboard back).
    private func openSearch() {
        focusesSearchOnAppear = true
        searchRecall += 1
        if showsSearch {
            isSearchFocused = true
        } else {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { isSearchOpen = true }
        }
    }

    /// The field goes once it has neither the keyboard nor words (the keyboard dismissed, its ✕, or "Clear search").
    private func closeSearchIfDone() {
        guard isSearchOpen, !isSearchFocused, viewModel.query.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { isSearchOpen = false }
    }

    // MARK: - Header

    /// The halves, the networks, and why the half picked is empty: above both layouts. The search replaces the halves with its results.
    @ViewBuilder
    private var header: some View {
        @Bindable var viewModel = viewModel
        VStack(alignment: .leading, spacing: 14) {
            if showsSearch {
                SearchField(text: $viewModel.query, prompt: "Search titles", isFocused: $isSearchFocused)
                    .accessibilityIdentifier("takes.search")
                    .onAppear {
                        guard focusesSearchOnAppear else { return }
                        focusesSearchOnAppear = false
                        isSearchFocused = true
                    }
                    .transition(.opacity)
            }
            if !viewModel.isSearching {
                let shelves = viewModel.shelves
                TakesShelfPicker(shelf: $viewModel.shelf) { shelves.count(of: $0) }
            }
            TakesFilterChips(
                scope: viewModel.scope, onClearScope: { viewModel.clearScope() },
                platform: $viewModel.filter.platform, fan: $filterFan, options: viewModel.platformOptions
            )
            .padding(.horizontal, -Metrics.gutter)
            .padding(.vertical, -6)
            if let emptiness = viewModel.emptiness {
                TakesEmptyHalf(
                    emptiness: emptiness, shelf: viewModel.shelf, onRecord: { presentation.present(.startRecording) },
                    onShowAll: {
                        switch emptiness {
                        case .network: viewModel.filter.platform = nil
                        case .search: viewModel.query = ""
                        default: viewModel.showEverything()
                        }
                    }
                )
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { TakesView(services: .preview) }
        .previewEnvironment()
}
#endif
