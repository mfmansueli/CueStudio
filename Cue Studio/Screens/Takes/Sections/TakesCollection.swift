//
//  TakesCollection.swift
//  Cue Studio
//

import SwiftUI

/// The videos of Takes in sections (`TakesBlock`), as a 9:16 grid or a list: each section's title with how many it holds ("Editing · 23"),
/// its cards or rows, "Show all 23 ›" when a moment holds more than it draws, and Waiting over a month closed, as a way in. The same on the
/// tab and on a moment's own screen (`TakesFocusView`), under a header of the caller's (the halves, the networks, why it is empty). The video
/// a reminder brought the creator to (`TakesViewModel.litVideoID`) is brought into view where it is drawn, and lit for a moment.
struct TakesCollection<Header: View>: View {
    let blocks: [TakesBlock]
    let layout: TakeLayout
    let viewModel: TakesViewModel
    let services: AppServices
    @Binding var fan: FilterFanState
    @Binding var reminding: TakeVideo?
    /// On a moment's own screen its title is the screen's.
    var showsTitles = true
    /// Bumped to bring the top of the list (the search field) into sight.
    var toTop = 0
    @ViewBuilder let header: () -> Header

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            Group { if layout == .grid { grid } else { list } }
                .onChange(of: toTop) {
                    withAnimation(.smooth(duration: 0.25)) { proxy.scrollTo(Self.top, anchor: .top) }
                }
                .task(id: viewModel.litVideoID) { await bringLitIntoView(proxy) }
        }
    }

    private static var top: String { "takes.top" }

    /// The lit video, when this list draws it, to the middle of the screen (Reduce Motion: there at once).
    private func bringLitIntoView(_ proxy: ScrollViewProxy) async {
        guard let id = viewModel.litVideoID, blocks.contains(where: { $0.videos.contains { $0.id == id } }) else { return }
        // A moment for the tab or the moment's screen to lay its videos out: a scroll asked before that goes nowhere.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { proxy.scrollTo(id, anchor: .center) }
    }

    // MARK: - Grid

    private var grid: some View {
        ScrollView {
            // Each section's title stays at the top while its videos scroll under it (a long Finished reads by month).
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: showsTitles ? [.sectionHeaders] : []) {
                header().padding(.horizontal, Metrics.gutter).padding(.top, 4).id(Self.top)
                ForEach(blocks) { block in
                    Section {
                        if case .waiting(let since) = block.kind, block.videos.isEmpty {
                            TakesWaitingRow(total: block.total, since: since) { viewModel.focus = .waiting }
                                .padding(.horizontal, Metrics.gutter)
                        } else {
                            cards(block.videos).padding(.horizontal, Metrics.gutter)
                            more(block).padding(.horizontal, Metrics.textGutter).padding(.top, 6)
                        }
                    } header: {
                        if showsTitles { pinnedTitle(of: block) }
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .foldsFilterFan($fan)
    }

    private func cards(_ videos: [TakeVideo]) -> some View {
        // Cards of about 160 pt, as many as the width holds: 2 on an iPhone, 4 on an iPad in portrait, 6 in landscape. One column at the
        // accessibility text sizes: in two, a card's title held a word.
        let columns = dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 160), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 14) {
            ForEach(videos) { video in
                Button { viewModel.open(video) } label: {
                    TakeVideoCard(
                        video: video, showsFirstStar: video.id == viewModel.firstStarVideoID, drawsStageTag: false,
                        isLit: video.id == viewModel.litVideoID
                    )
                }
                .buttonStyle(.plain)
                .contextMenu { TakesVideoMenu(video: video, viewModel: viewModel, reminding: $reminding) } preview: { peek(video) }
                .accessibilityIdentifier("takes.video.\(video.id)")
                // The step it waits for, a button of its own over the card (its pill 8 pt in from the poster's corner).
                .overlay(alignment: .topLeading) {
                    TakeStageTag(video: video) { viewModel.step(video) }.padding(.top, 8).padding(.leading, 8)
                }
            }
        }
    }

    // MARK: - List

    private var list: some View {
        List {
            Section {
                header()
                    .id(Self.top)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } header: {
                // A section without a header gets the inset list's empty title height above it; a zero one keeps the halves' control
                // as close under the toolbar as in the grid and in Scripts.
                Color.clear.frame(height: 0).listRowInsets(EdgeInsets())
            }
            ForEach(blocks) { block in
                Section {
                    if case .waiting(let since) = block.kind, block.videos.isEmpty {
                        TakesWaitingRow(total: block.total, since: since, inList: true) { viewModel.focus = .waiting }
                            .listRowInsets(EdgeInsets())
                            .cardRowSurface(Palette.surface, position: CardRowPosition(index: 0, count: 1))
                    } else {
                        rows(block.videos)
                        if block.hiddenCount > 0 {
                            more(block).listRowBackground(Color.clear).listRowSeparator(.hidden)
                        }
                    }
                } header: {
                    if showsTitles { title(of: block).textCase(nil) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListHeaderHeight, 0)
        .scrollContentBackground(.hidden)
        .foldsFilterFan($fan)
    }

    private func rows(_ videos: [TakeVideo]) -> some View {
        ForEach(Array(videos.enumerated()), id: \.element.id) { index, video in
            // Not a Button: the tag in its chips is one (`TakeStageTag`), and the rest of the row opens the video.
            TakeVideoRow(video: video, showsFirstStar: video.id == viewModel.firstStarVideoID) { viewModel.step(video) }
                .onTapGesture { viewModel.open(video) }
                .accessibilityAction { viewModel.open(video) }
                .listRowInsets(EdgeInsets())
                .cardRowSurface(
                    Palette.surface, position: CardRowPosition(index: index, count: videos.count), isLit: video.id == viewModel.litVideoID
                )
                .contextMenu { TakesVideoMenu(video: video, viewModel: viewModel, reminding: $reminding) } preview: { peek(video) }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { viewModel.delete(video) } label: { Label("Delete", systemImage: "trash") }
                        .tint(Palette.dangerFill)
                    if video.isApart {
                        Button { viewModel.open(video) } label: { Label("Edit video", systemImage: "film.stack") }
                            .tint(Palette.Takes.shareAction)
                    } else {
                        Button { viewModel.open(video, then: .share) } label: { Label("Share", systemImage: "square.and.arrow.up") }
                            .tint(Palette.Takes.shareAction)
                    }
                }
                .accessibilityIdentifier("takes.video.\(video.id)")
        }
    }

    // MARK: - Sections

    /// "Editing · 23"
    private func title(of block: TakesBlock) -> some View {
        Text(verbatim: BidiText.list([block.title, block.total.formatted(.number.locale(.interface))]))
            .cueFont(.title3, weight: .bold)
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("takes.section.\(block.id)")
    }

    private func pinnedTitle(of block: TakesBlock) -> some View {
        TakesPinnedTitle { title(of: block) }
    }

    /// "Show all 23 ›": the moment alone, on its own screen.
    @ViewBuilder
    private func more(_ block: TakesBlock) -> some View {
        if block.hiddenCount > 0, let focus = block.focus {
            Button { viewModel.focus = focus } label: {
                HStack(spacing: 4) {
                    Text("Show all \(block.total)")
                    Image(systemName: "chevron.forward").font(.cue(13, weight: .semibold, for: dynamicTypeSize))
                }
                .cueFont(.subheadline, weight: .semibold)
                .foregroundStyle(Palette.accText)
                .frame(minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("takes.showAll.\(block.id)")
        }
    }

    /// The lifted card. The system draws it outside this screen's hierarchy, without the services the app hands its screens, so it
    /// gets all of them here (its poster, `TakeThumbnail`, reads two); without them holding a video crashed.
    private func peek(_ video: TakeVideo) -> some View {
        TakeVideoCard(video: video)
            .frame(width: 220)
            .padding(10)
            .background(Palette.bg)
            .environment(services)
    }
}
