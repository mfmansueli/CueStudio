//
//  UniverseShareSheet.swift
//  Cue Studio
//

import SwiftUI

/// 9.2 · Share your {year}: the 9:16 card, **Image | 6 s video**, **Show numbers** and **Show @handle**, and the two buttons: **Save to Photos** (glass)
/// and **Share…** (yellow; the system share sheet).
struct UniverseShareSheet: View {
    @State var viewModel: UniverseShareViewModel
    @Environment(ToastService.self) private var toast

    private static let previewWidth: CGFloat = 150

    private var saveButton: some View {
        Button { Task { await viewModel.save() } } label: { Text("Save to Photos").frame(maxWidth: .infinity) }
            .buttonStyle(.cueSecondary(.large))
            .accessibilityIdentifier("universeShare.save")
    }

    private var shareButton: some View {
        Button { Task { await viewModel.share() } } label: { Text("Share…").frame(maxWidth: .infinity) }
            .buttonStyle(.cuePrimary(.large))
            .accessibilityIdentifier("universeShare.share")
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("Share your \(String(viewModel.snapshot.year))").cueFont(.headline, weight: .semibold)
            // The board's preview: the card at 150 pt wide.
            viewModel.card()
                .scaleEffect(Self.previewWidth / UniverseShareOptions.cardSize.width)
                .frame(width: Self.previewWidth, height: UniverseShareOptions.cardSize.height * Self.previewWidth / UniverseShareOptions.cardSize.width)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 20, y: 16)
                // One element: the card's words and map are the image, named once.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Preview of your universe card"))
                .accessibilityIdentifier("universeShare.preview")
            Picker(String(inInterfaceLanguage: LocalizedStringResource(
                "format.file", defaultValue: "Format",
                comment: "The file format a video is saved or shared as: HEVC | H.264 in the recorder's camera sheet, Image | video when sharing the universe."
            )), selection: $viewModel.options.kind) {
                Text("Image").tag(UniverseShareOptions.Kind.image)
                Text("6 s video").tag(UniverseShareOptions.Kind.video)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("universeShare.kind")
            VStack(spacing: 0) {
                Toggle("Show numbers", isOn: $viewModel.options.showsNumbers)
                    .accessibilityIdentifier("universeShare.numbers")
                Divider().padding(.vertical, 10)
                Toggle("Show @handle", isOn: $viewModel.options.showsHandle)
                    .accessibilityIdentifier("universeShare.handle")
            }
            .tint(Palette.successText)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .continuous))
            // Side by side while both names fit whole, else one over the other ("Enregistrer dans Photos" on an SE; owner, 02/11/2026:
            // no label is ever cut).
            ViewThatFits(in: .horizontal) {
                FairShareLayout(spacing: 12) {
                    saveButton
                    shareButton
                }
                VStack(spacing: 10) {
                    shareButton
                    saveButton
                }
            }
            .disabled(viewModel.isRendering)
            status
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 16)
        .fittedSheet()
        // "Saved to Photos" shows on this short sheet, not under it.
        .toastHost(inSheet: true)
        .cueSheet(item: $viewModel.sharedFile) { file in ActivityView(items: [file.url]).presentationDetents([.medium, .large]) }
        .onChange(of: viewModel.phase) { _, phase in
            if phase == .saved { toast.show(String(localized: "Saved to Photos")) }
            if phase == .failed { toast.show(String(localized: "Couldn't save · Try again"), kind: .problem) }
        }
    }

    @ViewBuilder
    private var status: some View {
        if case .rendering(let progress) = viewModel.phase {
            ProgressView(value: progress).tint(Palette.acc).accessibilityIdentifier("universeShare.progress")
        }
    }
}
