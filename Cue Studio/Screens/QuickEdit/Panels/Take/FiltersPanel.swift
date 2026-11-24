//
//  FiltersPanel.swift
//  Cue Studio
//

import SwiftUI

/// Filters (whole take, or the picked clip alone when opened from it): Original and the collection
/// (Natural, Studio, Soft, Cinema, Warm Editorial, Retro, Mono Soft, Mono Contrast), each shown on a
/// real frame of the video in scope, at the intensity it starts with, on cards kept low so the video keeps its room; Intensity
/// for the picked one, over the cards.
/// A filter from before the collection shows only while it is the one picked. Reset takes the
/// filter off what the panel changes: the whole video, or the clip (whatever the whole video has).
struct FiltersPanel: View {
    @Bindable var viewModel: QuickEditViewModel

    @Environment(VideoThumbnailService.self) private var thumbnails
    @State private var previews: [VideoFilter: UIImage] = [:]
    /// The cards widen with the text size (to 96 pt; 128 at the accessibility sizes), so a name like "Editorial" fits whole on its line.
    @ScaledMetric(relativeTo: .caption) private var scaledCardWidth: CGFloat = 62
    @Environment(\.dynamicTypeSize) private var typeSize

    private var cardWidth: CGFloat { min(max(62, scaledCardWidth), typeSize.isAccessibilitySize ? 128 : 96) }
    /// The thumbnail's height (owner, canvas 2 F8: the panel stays compact): 64 pt, down from 88.
    static let thumbnailHeight: CGFloat = 64

    var body: some View {
        PanelFrame(viewModel: viewModel, panel: .filters, onReset: reset, compare: viewModel.look.pictureCompare) {
            // Over the cards (owner, canvas 2 F8): the slider of the filter on the video is the first thing in sight.
            if viewModel.look.currentFilter != .original {
                PanelSlider(
                    label: String(localized: "Intensity"), value: viewModel.look.currentFilterAmount * 100, range: CueSliderSpec.filterIntensity.range,
                    step: CueSliderSpec.filterIntensity.step ?? 1, defaultValue: CueSliderSpec.filterIntensity.defaultValue,
                    format: .percent, identifier: "edit.filter.intensity"
                ) { viewModel.look.setFilterAmount($0 / 100) }
            }
            ScrollView(.horizontal) {
                // Top-aligned: a name on two lines doesn't push its thumbnail down.
                HStack(alignment: .top, spacing: 8) {
                    ForEach(shownFilters) { filter in
                        card(filter)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -16)
        }
        .task(id: previewKey) { await loadPreviews() }
    }

    /// Original and the collection; a filter from before it, too, while it is the one picked.
    private var shownFilters: [VideoFilter] {
        viewModel.look.currentFilter.isLegacy ? VideoFilter.editorFilters + [viewModel.look.currentFilter] : VideoFilter.editorFilters
    }

    /// The frame the thumbnails are drawn from: it changes with the clip in scope.
    private var previewKey: String {
        let source = viewModel.look.filterPreviewSource
        return "\(source.url.path(percentEncoded: false))@\(Int(source.time * 10))@\(source.orientation)"
    }

    /// Once there is a filter to take off: the whole video's, or the one a clip shows.
    private var reset: (() -> Void)? {
        guard viewModel.look.hasFilterSettings else { return nil }
        return { viewModel.look.resetFilter() }
    }

    private func card(_ filter: VideoFilter) -> some View {
        let isOn = viewModel.look.currentFilter == filter
        return Button { viewModel.look.pickFilter(filter) } label: {
            VStack(spacing: 6) {
                Group {
                    if let image = previews[filter] {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Palette.surface2
                    }
                }
                .frame(width: cardWidth, height: Self.thumbnailHeight)
                .clipShape(RoundedRectangle(cornerRadius: Metrics.editorInsetRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Metrics.editorInsetRadius, style: .continuous).strokeBorder(isOn ? Palette.acc : .clear, lineWidth: 2))
                // Two lines broken between words, never inside one (owner, 02/11/2026: no label is ever cut).
                WholeWordsLabel(text: filter.label, minimumScale: 0.8)
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(isOn ? Palette.accText : Palette.ink2)
                    .frame(width: cardWidth)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("edit.filter.\(filter.rawValue)")
    }

    private func loadPreviews() async {
        let key = previewKey
        if let kept = FilterPreviews.kept(for: key) {
            previews = kept
            return
        }
        let source = viewModel.look.filterPreviewSource
        let frame: UIImage?
        if source.time == 0.3 && source.url == viewModel.videoURL {
            frame = await thumbnails.thumbnail(for: source.url, maxPixelSize: 240)
        } else {
            frame = await thumbnails.frames(for: source.url, at: [source.time], tolerance: 0.25, maxPixelSize: 240).first ?? nil
        }
        guard let frame, !Task.isCancelled else { return }
        let orientation = source.orientation
        let rendered = await Task.detached { FilterPreviews.render(frame.shaped(by: orientation), key: key) }.value
        if !Task.isCancelled { previews = rendered }
    }
}
