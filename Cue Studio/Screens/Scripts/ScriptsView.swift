//
//  ScriptsView.swift
//  Cue Studio
//

import SwiftUI

/// Home (v30 · 3.1, 3.2): the scripts on top, each at its stage on the way to a posted video, and the AI dock fixed at the bottom
/// (`ScriptsDock`). The title, the search's magnifier, the Logbook and "+" are the system's navigation bar; the magnifier opens the search field
/// at the top of the list, and the dock stays while searching. Tap opens, swipe for actions, hold to preview.
struct ScriptsView: View {
    @State private var viewModel: ScriptsViewModel

    @Environment(ScriptLibraryService.self) private var library
    @Environment(TakeLibraryService.self) private var takes
    @Environment(TakeFinishService.self) private var finishes
    @Environment(PresentationService.self) private var presentation
    @Environment(CreatorProfileService.self) private var profile
    @Environment(LanguageService.self) private var languages
    @Environment(TopicTaggingService.self) private var tagging
    @Environment(IdeaDraftService.self) private var ideaDraft
    @Environment(ScriptStarter.self) private var starter
    @Environment(LogbookService.self) private var logbook
    @Environment(ToastService.self) private var toast
    @Environment(DocumentImportService.self) private var importer
    @Environment(FirstVoyageService.self) private var voyage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Goes up when Apple Intelligence may have changed outside Cue (back to the front, or a model getting ready): the dock asks again.
    @State private var availabilityCheck = 0
    /// The dock's field has the keyboard: the list dims.
    @State private var isDockEditing = false
    /// The search field at the top of the list has the keyboard.
    @FocusState private var isSearchFocused: Bool
    /// The magnifier opened the search field; it goes again once it has neither the keyboard nor words.
    @State private var isSearchOpen = false
    /// The field takes the keyboard when it appears (only right after the magnifier, not when a scroll brings it back).
    @State private var focusesSearchOnAppear = false
    /// Goes up when the magnifier asks for a field already open: the list scrolls back to it, which may be out of sight with its words.
    @State private var searchRecall = 0
    /// Whether the dock's first row is folded away by the list scrolling.
    @State private var isDockFolded = false
    /// Reads the scroll for the fold. It changes on every frame of a scroll without redrawing the screen; only `isDockFolded` does.
    @State private var dockFold = DockFold()
    /// The list is scrolling: the dock's wave waits (`DockWaveHost`).
    @State private var isListScrolling = false
    /// The filter row, folded into the chosen chip or open (`FilterFan`).
    @State private var filterFan = FilterFanState()
    /// Whether there was ever a script: an empty library is then the returning state, not the first use.
    @State private var history: LibraryHistory

    /// Tells the idea card whether Apple Intelligence can write.
    private let writer: ScriptWriting?
    /// Which takes have an edit left open: a row's stage reads it.
    private let drafts: QuickEditDraftStoring?

    init(
        library: ScriptLibraryService, toast: ToastService, logbook: LogbookService, writer: ScriptWriting? = nil,
        drafts: QuickEditDraftStoring? = nil, defaults: UserDefaults = .standard
    ) {
        _viewModel = State(initialValue: ScriptsViewModel(library: library, toast: toast, logbook: logbook))
        _history = State(initialValue: LibraryHistory(defaults: defaults))
        self.writer = writer
        self.drafts = drafts
    }

    /// How much of its colour the list keeps while the dock's field has the keyboard (09 §6: brightness 0.5).
    private static let dockDimLevel = 0.5

    var body: some View {
        @Bindable var viewModel = viewModel
        content
            // The board's "brightness 0.5 + blur 3 pt" (09 §6): every colour at half, so the cards stay cards. (`.brightness(-0.3)` took 0.3 off
            // each channel, which turned every dark card into flat black next to the lighter sky.)
            .colorMultiply(isDockEditing ? Color(white: Self.dockDimLevel) : .white)
            .blur(radius: isDockEditing ? 3 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : CueMotion.dockDim, value: isDockEditing)
            .overlay { if isDockEditing { Color.clear.contentShape(Rectangle()).onTapGesture { endEditing() } } }
            // A document dragged in (from Files or the Finder beside Cue) opens in "Import" to review, as if picked in Files there.
            .dropHighlight(for: DroppedDocument.self, isEnabled: presentation.isAtTabs && !viewModel.isSelecting) { documents in
                guard let first = documents.first else { return }
                documents.dropFirst().forEach { $0.discard() }
                importer.hold(.dropped(first))
                presentation.present(.importScript)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Selecting has the screen to itself (its bar takes the dock's place). The search keeps the dock: its field is at the top of
                // the list (the owner's call, 6/10/2026).
                if !viewModel.isSelecting {
                    VStack(spacing: 10) {
                        // The first voyage's next step, 10 pt above the dock; the My Cue Voice question waits while it has one.
                        VoyageFloatingTip(place: .scripts, isQuiet: isQuiet)
                        VoiceQuestionTipHost(place: .scripts, isQuiet: isQuiet && voyage.floatingStep == nil)
                        ScriptsDock(
                            showsFormat: true, isFolded: isDockFolded, isEditing: $isDockEditing,
                            unavailableReason: writerUnavailableReason
                        )
                        .accessibilityIdentifier(isFirstVisit ? "empty.promptCard" : "scripts.promptCard")
                        .environment(\.isScriptsListScrolling, isListScrolling)
                        .environment(\.isScriptsSearchTyping, isSearchFocused)
                    }
                    // The list doesn't feel the fold: the room the dock keeps under it stays the same (empty space, which lets touches
                    // through, takes the folded row's place). A list whose end moved with the dock jumped by itself under it, which
                    // unfolded the dock, which moved the list again.
                    .padding(.top, isDockFolded ? ScriptsDock.foldHeight : 0)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // While the search has the keyboard, the dock stays at the bottom under it instead of riding up with it: above the keyboard it
            // covered the results (and "No matches"). It is back in sight as soon as the keyboard goes (a scroll sends it away).
            .ignoresSafeArea(isSearchFocused ? .keyboard : [], edges: .bottom)
            .skyBackground()
            // New scripts get their topic (on this iPhone) once they are long enough to say what they are about.
            .task(id: library.scripts.filter { $0.topic == nil }.map(\.id)) { await tagging.tagUntagged() }
            // A library that has held a script (written, imported, seeded, or already there when the app opened) is never "first use" again.
            .onChange(of: library.scripts.count, initial: true) { _, count in history.note(scriptCount: count) }
            // Apple Intelligence turned on or off in the iPhone's Settings, or a model that finished downloading, is seen on the way back.
            .onChange(of: scenePhase) { _, phase in if phase == .active { availabilityCheck += 1 } }
            .task(id: availabilityCheck) {
                guard writer?.drafting(in: languages.scriptLanguage).cause == .modelPreparing else { return }
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { availabilityCheck += 1 }
            }
            // Find with no list to search (the empty Scripts): nothing to open, and nothing left waiting for a list to come.
            .onChange(of: presentation.wantsScriptsSearch, initial: true) { _, wants in
                if wants, emptyState != .list { presentation.wantsScriptsSearch = false }
            }
            .navigationTitle("Scripts")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar { toolbarItems }
            .alert("New folder", isPresented: $viewModel.isNamingFolder) {
                TextField("Folder name", text: $viewModel.newFolderName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { viewModel.confirmNewFolder() }
            }
    }

    /// The first visit: no scripts yet (the dock names the empty prompt card, and the first visit only has its own tip).
    private var isFirstVisit: Bool {
        emptyState.isEmpty
    }

    /// The list, the skeleton, or one of the two empty states.
    private var emptyState: ScriptsEmptyState {
        history.state(hasLoaded: library.hasLoaded, scriptCount: library.scripts.count)
    }

    /// Nothing else has the screen, so a tip may come: no sheet, prompter, toast or keyboard, no selection or search.
    private var isQuiet: Bool {
        presentation.sheet == nil && presentation.prompter == nil && presentation.selectedTab == .scripts
            && presentation.scriptsPath.isEmpty && !isDockEditing && !viewModel.isSelecting && !isSearchFocused
            && toast.message == nil
    }

    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Folds or unfolds the dock's first row as one movement: the row, the glass around it and the end of the list (09 §6).
    private func foldDock(_ folded: Bool) {
        guard folded != isDockFolded else { return }
        withAnimation(reduceMotion ? nil : CueMotion.dockFold) { isDockFolded = folded }
    }

    /// The search field is in the list: opened by the magnifier, or still holding words.
    private var showsSearch: Bool {
        isSearchOpen || !viewModel.query.isEmpty
    }

    /// The magnifier: opens the search field at the top of the list with the keyboard (or gives an open one the keyboard back).
    private func openSearch() {
        if showsSearch {
            // Scrolled away with its words, the field is out of sight (or not drawn at all, far up a long list): the list goes back to it,
            // and a row drawn again on the way takes the keyboard as it appears.
            focusesSearchOnAppear = true
            searchRecall += 1
            isSearchFocused = true
        } else {
            focusesSearchOnAppear = true
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { isSearchOpen = true }
        }
    }

    /// The field goes once it has neither the keyboard nor words (the keyboard dismissed, its ✕, or "Clear search").
    private func closeSearchIfDone() {
        guard isSearchOpen, !isSearchFocused, viewModel.query.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { isSearchOpen = false }
    }

    /// The search's magnifier, Logbook and "+" in the bar's glass: the Logbook in Cue's yellow, the magnifier and "+" in the light lilac
    /// (the owner swapped them, 30/10/2026: the Logbook is the one that stands out).
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            // Only with scripts to search (the empty Scripts has no list).
            if emptyState == .list {
                Button(action: openSearch) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Palette.aiTextStrong)
                }
                .accessibilityLabel(Text("Search"))
                .accessibilityIdentifier("scripts.searchButton")
            }
            // Always there, the first visit included (the owner's call, 6/10/2026: the empty Scripts has its Logbook too).
            Button { presentation.present(.logbook) } label: {
                CueIconView(.logbook, size: 20)
                    .foregroundStyle(Palette.accText)
                    .overlay(alignment: .topTrailing) { logbookBadge }
            }
            .accessibilityLabel(Text("Logbook"))
            .accessibilityValue(logbook.waiting.isEmpty ? Text(verbatim: "") : Text("\(logbook.waiting.count) ideas waiting"))
            .accessibilityIdentifier("scripts.logbookButton")
            Button { presentation.present(.newScript()) } label: {
                Image(systemName: "plus")
                    .foregroundStyle(Palette.aiTextStrong)
            }
            .accessibilityLabel(Text("New script"))
            .accessibilityIdentifier("scripts.newButton")
        }
    }

    @ViewBuilder
    private var logbookBadge: some View {
        if !logbook.waiting.isEmpty {
            Text(verbatim: "\(logbook.waiting.count)")
                .monoFont(size: 9.5, weight: .bold)
                .foregroundStyle(Palette.bg)
                .padding(.horizontal, 4)
                .frame(minWidth: 16, minHeight: 16)
                .background(Palette.aiText, in: Capsule())
                .offset(x: 10, y: -8)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch emptyState {
        case .loading:
            // The structure of the list, with the shine (04 · Global states): no spinner over content.
            VStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { _ in ScriptRowSkeleton() }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 16)
            .accessibilityIdentifier("scripts.loading")
        case .firstUse, .returning:
            EmptyLibraryView(
                kind: emptyState == .firstUse ? .firstUse : .returning,
                onWrite: newBlankScript,
                onImport: { presentation.present(.importScript) }
            )
        case .list:
            scriptList
        }
    }

    /// Why Apple Intelligence can't draft the dock's ideas now, or nil when it can: Cue's switch, the iPhone, the model, or a Script Language
    /// it doesn't write (on Auto-detect the idea's language is told when it is sent). Asked again each time Cue comes back to the front and,
    /// while the model gets ready, every half a minute (`availabilityCheck`): nothing tells the screen when those change.
    private var writerUnavailableReason: String? {
        _ = availabilityCheck
        // Ultra picked (and allowed) writes without Apple Intelligence.
        if starter.writesWithUltra { return nil }
        return writer?.drafting(in: languages.scriptLanguage).note
    }

    private var scriptList: some View {
        @Bindable var viewModel = viewModel
        let groups = viewModel.groups(takeCount: { takes.count(for: $0) })
        return ScrollViewReader { proxy in
            List {
                // The search (once the magnifier opened it), then the platform filters: free blocks under the large title. Nothing counts
                // the scripts there (the owner took "8 SCRIPTS · 3 READY" off, 30/10/2026); a row of no height marks the top the search
                // scrolls back to.
                blockRow(top: 0) { Color.clear.frame(height: 0) }
                    .accessibilityHidden(true)
                    .id(Self.listTop)
                if showsSearch {
                    blockRow(top: 14) {
                        SearchField(text: $viewModel.query, prompt: "Search scripts", isFocused: $isSearchFocused)
                            .accessibilityIdentifier("scripts.search")
                            .onAppear {
                                guard focusesSearchOnAppear else { return }
                                focusesSearchOnAppear = false
                                isSearchFocused = true
                            }
                    }
                    .transition(.opacity)
                }
                blockRow(top: 16, horizontal: 0) {
                    // Platform first: it is how creators think about their day.
                    PlatformFilterChips(
                        filters: viewModel.filters, selection: $viewModel.filter, fan: $filterFan, count: { viewModel.count(for: $0) },
                        deleteFolder: { viewModel.deleteFolder($0) }
                    )
                }
                if let empty = viewModel.emptyResult {
                    Section { emptyResultView(empty) }
                } else {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        Section {
                            groupHeader(group, showsSelect: index == 0)
                                .listRowInsets(EdgeInsets(top: 22, leading: Metrics.gutter, bottom: 0, trailing: Metrics.gutter))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            ForEach(Array(group.scripts.enumerated()), id: \.element.id) { position, script in
                                row(for: script, state: group.state)
                                    .listRowInsets(EdgeInsets(top: 0, leading: Metrics.gutter, bottom: 0, trailing: Metrics.gutter))
                                    .listRowBackground(
                                        ScriptRowBackground(position: CardRowPosition(index: position, count: group.scripts.count))
                                            .padding(.horizontal, Metrics.gutter)
                                    )
                                    .listRowSeparator(.hidden)
                            }
                        }
                        .listSectionSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .listSectionSpacing(0)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .onScrollGeometryChange(for: DockFold.Position.self) { geometry in
                // From the top of the list (0) to the farthest it scrolls, whatever the bars above and the dock below cover.
                DockFold.Position(
                    offset: geometry.contentOffset.y + geometry.contentInsets.top,
                    end: geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom - geometry.containerSize.height
                )
            } action: { _, position in
                foldDock(dockFold.update(position, isEditing: isDockEditing, assistiveTechnology: voiceOver || switchControl))
            }
            .onScrollPhaseChange { _, phase in
                dockFold.phase = "\(phase)"
                if phase.isScrolling != isListScrolling { isListScrolling = phase.isScrolling }
            }
            .foldsFilterFan($filterFan)
            .onChange(of: isDockEditing) { _, editing in
                if editing { foldDock(dockFold.unfold()) }
            }
            .onChange(of: voiceOver || switchControl) { _, assisted in
                if assisted { foldDock(dockFold.unfold()) }
            }
            .safeAreaInset(edge: .bottom) {
                if viewModel.isSelecting {
                    SelectionBar(
                        count: viewModel.selection.count,
                        folders: library.folders,
                        canMove: !viewModel.selectedScripts.isEmpty,
                        onMove: { viewModel.moveSelection(to: $0) },
                        onNewFolder: { viewModel.startNewFolder(moving: viewModel.selectedScripts) },
                        onDuplicate: viewModel.duplicateSelection,
                        allSelected: viewModel.selectsAllShown,
                        onSelectAll: viewModel.toggleSelectAll,
                        onDelete: viewModel.deleteSelection
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .hidesCueTabBar(viewModel.isSelecting)
            .animation(.smooth(duration: 0.25), value: viewModel.isSelecting)
            // The magnifier brings the field into sight from anywhere in the list.
            .onChange(of: isSearchOpen) { _, open in
                if open { withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { proxy.scrollTo(Self.listTop, anchor: .top) } }
            }
            .onChange(of: searchRecall) {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { proxy.scrollTo(Self.listTop, anchor: .top) }
            }
            .onChange(of: isSearchFocused) {
                // Focused already: a row drawn again later doesn't take the keyboard back by itself.
                if isSearchFocused { focusesSearchOnAppear = false }
                closeSearchIfDone()
            }
            // Find in the iPad's menu bar (⌘F): the magnifier's search, with the keyboard.
            .onChange(of: presentation.wantsScriptsSearch, initial: true) { _, wants in
                guard wants else { return }
                presentation.wantsScriptsSearch = false
                openSearch()
            }
            .onChange(of: viewModel.query) { closeSearchIfDone() }
        }
    }

    /// The list's first row, where the magnifier scrolls to.
    private static let listTop = "scripts.top"

    /// A free block of the list (no card behind it, no separator): the header, the idea card, the filters.
    private func blockRow<Content: View>(top: CGFloat, horizontal: CGFloat = Metrics.gutter, @ViewBuilder content: () -> Content) -> some View {
        content()
            .listRowInsets(EdgeInsets(top: top, leading: horizontal, bottom: 0, trailing: horizontal))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    // MARK: - Rows

    private func row(for script: Script, state: ScriptState) -> some View {
        let rowView = ScriptRow(
            script: script, state: state, line: line(of: script, state: state), videoCount: takes.videoCount(for: script.id),
            topic: tagging.world(of: script).map { ($0.topic.label, $0.color) }, showsTrailing: !viewModel.isSelecting,
            isSelected: viewModel.isSelecting ? viewModel.selection.contains(script.id) : nil,
            onRecord: { actions.record(script) },
            onTakes: { presentation.openTakes(TakesRequest(script: script.id, title: script.displayTitle)) }
        )
        return Group {
            if viewModel.isSelecting {
                // The row picks the script (its mark is inside the card, not on its edge where the list's edit mode put it).
                let isSelected = viewModel.selection.contains(script.id)
                Button {
                    Haptics.selection()
                    viewModel.toggleSelection(of: script.id)
                } label: {
                    rowView.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            } else {
                // The row opens its page, whatever its state (a draft straight into writing); a recorded script's videos are its "×3 ›".
                NavigationLink(value: ScriptRoute(scriptID: script.id, startsEditing: state == .draft)) { rowView }
                    .navigationLinkIndicatorVisibility(.hidden)
            }
        }
        // The system's swipe actions: Record in the record red, More in the system's grey. No full swipe: a long swipe must never start a
        // recording by itself. None while selecting.
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !viewModel.isSelecting {
                Button { actions.record(script) } label: {
                    Label("Record", systemImage: "record.circle")
                }
                .tint(Palette.record)
                // More opens the row's own menu (the long press's, without the preview) as the system's menu, which finds its room on the
                // screen by itself: above the button on the last rows, never under the dock or the tab bar. Its items keep the app's
                // tint (the grey is only the button's).
                Menu {
                    ScriptActionsMenu(script: script, folders: library.folders, actions: actions)
                        .tint(Palette.accText)
                        // Swipe actions fill their symbols; the menu keeps the long press's outlined ones.
                        .symbolVariant(.none)
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .tint(.gray)
            }
        }
        .contextMenu {
            ScriptActionsMenu(script: script, folders: library.folders, actions: actions)
        } preview: {
            ScriptPreviewCard(script: script, readSeconds: readSeconds(script))
        }
        .accessibilityIdentifier("scripts.row.\(script.id.uuidString)")
    }

    /// "READY TO RECORD" in green, "DRAFTS" in purple and "RECORDED" quiet: mono capitals at 12 with wide tracking, no counts (the owner,
    /// 30/10/2026); Select ends the first one in the same type.
    private func groupHeader(_ group: ScriptGroup, showsSelect: Bool) -> some View {
        // Side by side while both fit on one line; at the large sizes Select goes under the name, so neither word is ever broken in two
        // ("SELECION / AR", "PRONTO / S").
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                groupName(group)
                Spacer()
                if showsSelect { selectButton }
            }
            VStack(alignment: .leading, spacing: 4) {
                groupName(group)
                // At the accessibility text sizes the word is taller than the room its touch keeps (44 pt less 2 × 16): it takes its 44.
                if showsSelect { selectButton.padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 16 : 0) }
            }
        }
        .textCase(nil)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func groupName(_ group: ScriptGroup) -> some View {
        Text(groupTitle(group))
            .monoFont(size: 12, weight: .semibold)
            .textCase(.uppercase)
            .interfaceTracking(1.4)
            .foregroundStyle(groupColor(group))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("scripts.group.\(group.state.rawValue)")
    }

    private var selectButton: some View {
        Button {
            Haptics.selection()
            viewModel.toggleSelecting()
        } label: {
            Text(viewModel.isSelecting ? "Done" : "Select")
                .monoFont(size: 12, weight: .semibold)
                .textCase(.uppercase)
                .interfaceTracking(1.4)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Palette.ink2)
                // The touch reaches the full 44 pt; the row it sits in keeps the word's height.
                .frame(minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -16)
        .accessibilityIdentifier("scripts.selectButton")
    }

    private func groupTitle(_ group: ScriptGroup) -> String {
        switch group.state {
        case .ready: String(inInterfaceLanguage: LocalizedStringResource("scripts.group.ready", defaultValue: "Ready to record"))
        case .draft: String(localized: "Drafts")
        case .recorded: String(inInterfaceLanguage: LocalizedStringResource("scripts.group.recorded", defaultValue: "Recorded"))
        }
    }

    private func groupColor(_ group: ScriptGroup) -> Color {
        switch group.state {
        case .ready: Palette.successText
        case .draft: Palette.Scripts.draftText
        case .recorded: Palette.ink2
        }
    }

    /// Nothing under the card: the search, the platform or the folder has no script. The way out is the idea card above.
    @ViewBuilder
    private func emptyResultView(_ empty: ScriptsViewModel.EmptyResult) -> some View {
        Group {
            switch empty {
            case .search:
                EmptyState(
                    title: "No matches", message: "Try another word.", actionTitle: "Clear search",
                    action: { viewModel.query = "" }, accessibilityPrefix: "scripts.empty"
                )
            case .platform(let platform):
                EmptyState(
                    title: "No \(platform.label) scripts yet", message: "Your next idea can start one.",
                    actionTitle: "Create for \(platform.label)",
                    action: {
                        ideaDraft.platform = platform
                        viewModel.filter = .all
                        ideaDraft.wantsFocus = true
                    },
                    accessibilityPrefix: "scripts.empty"
                )
            case .folder(let name):
                EmptyState(
                    title: "“\(name)” is empty", message: "Move a script here from its menu.", actionTitle: "Show all scripts",
                    action: { viewModel.filter = .all }, accessibilityPrefix: "scripts.empty"
                )
            }
        }
        .padding(.vertical, 24)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    // MARK: - Actions

    private var actions: ScriptActions {
        ScriptActions(
            record: { presentation.openPrompter(scriptID: $0.id, mode: .selfie) },
            studio: { presentation.openPrompter(scriptID: $0.id, mode: .studio) },
            edit: { presentation.scriptsPath.append(ScriptRoute(scriptID: $0.id, startsEditing: true)) },
            duplicate: { viewModel.duplicate($0) },
            move: { viewModel.move([$0.id], to: $1) },
            moveToNewFolder: { viewModel.startNewFolder(moving: [$0.id]) },
            delete: { viewModel.delete($0) },
            setLanguage: { library.setLanguage($1, of: $0.id) }
        )
    }

    private func readSeconds(_ script: Script) -> TimeInterval {
        script.readSeconds
    }

    private func line(of script: Script, state: ScriptState) -> ScriptRowLine {
        ScriptRowLine(
            script: script, state: state, takes: takes.takes(for: script.id), hasDraft: { [drafts] in drafts?.hasDraft(for: $0) ?? false },
            finish: { [finishes] in finishes.finish(of: $0) }
        )
    }

    private func newBlankScript() {
        starter.newBlank(platform: profile.profile.defaultPlatform)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        ScriptsView(library: AppServices.preview.library, toast: AppServices.preview.toast, logbook: AppServices.preview.logbook)
    }
    .previewEnvironment()
}
#endif
