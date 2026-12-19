//
//  BeforeYouEditSheet.swift
//  Cue Studio
//

import SwiftUI

/// Before you edit (DESIGN_PROJECT §5.4, "Editar um vídeo em partes"): a system list of the video's parts in the script's order, each by its
/// first words with the take that plays ("3 takes ›" opens the others in place, each with ▶︎ to watch it full screen, `TryPreviewView`), a part
/// not recorded dashed with Record ›, Cut long pauses, and Edit video pinned at the bottom. Opened by Edit video the first time a video in parts
/// is put together (`PartsSheetPlan.needsSheet`).
struct BeforeYouEditSheet: View {
    @State private var viewModel: BeforeYouEditViewModel
    /// Record › on a part not recorded: the recorder at its words.
    let onRecord: (ScriptPlace) -> Void
    /// Edit video: the editor opens on the first take with the rest.
    let onEdit: (PartsOpening) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(viewModel: BeforeYouEditViewModel, onRecord: @escaping (ScriptPlace) -> Void, onEdit: @escaping (PartsOpening) -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onRecord = onRecord
        self.onEdit = onEdit
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        NavigationStack {
            List {
                Section {
                    ForEach(Array(viewModel.rows.enumerated()), id: \.element.id) { index, row in
                        rowView(row, index: index)
                        if viewModel.expanded == row.id {
                            ForEach(row.takes) { take in takeRow(take, in: row) }
                        }
                    }
                } header: {
                    Text(verbatim: viewModel.summary)
                        .accessibilityIdentifier("beforeYouEdit.summary")
                }
                Section {
                    Toggle(isOn: $viewModel.cutsLongPauses) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: PartsWords.cutLongPauses).cueFont(.body)
                            Text(verbatim: viewModel.pausesUnreliable ? PartsWords.pausesUnreliable : PartsWords.keepsABreath)
                                .cueFont(.footnote)
                                .foregroundStyle(Palette.ink2)
                        }
                    }
                    .disabled(viewModel.pausesUnreliable)
                    // The sheet's ink tint would make the switch, when on, a white pill hiding its white knob: the app's switch colour
                    // instead (`SettingToggleRow`).
                    .tint(Palette.success)
                    .accessibilityIdentifier("beforeYouEdit.cutPauses")
                }
            }
            .safeAreaInset(edge: .bottom) { editButton }
            .navigationTitle(Text(verbatim: PartsWords.beforeYouEdit))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("beforeYouEdit.cancel")
                }
            }
            .cueFullScreenCover(item: $viewModel.preview) { shown in
                TryPreviewView(sheet: viewModel, shown: shown)
            }
        }
        .tint(Palette.ink)
        .presentationDetents([.fraction(0.62), .large])
        .cueSheetSurface()
        // Share on parts still apart says "Put your parts together first" as the sheet comes up: it shows over the sheet, not under it.
        .toastHost(inSheet: true)
        .accessibilityIdentifier("beforeYouEdit.sheet")
    }

    // MARK: - Rows

    @ViewBuilder
    private func rowView(_ row: PartsSheetRow, index: Int) -> some View {
        switch row.kind {
        case .recorded: recordedRow(row, index: index)
        case .notRecorded(let place): missingRow(row, place: place, index: index)
        }
    }

    /// At the accessibility sizes "2 takes ›" goes under the words, as Record › does: beside them it left the part's words one letter
    /// ("„O…", German at the largest size, 19/12/2026).
    @ViewBuilder
    private func recordedRow(_ row: PartsSheetRow, index: Int) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                includeButton(row, index: index)
                takesButton(row, index: index).padding(.leading, 36)
            }
        } else {
            HStack(spacing: 12) {
                includeButton(row, index: index)
                takesButton(row, index: index)
            }
        }
    }

    private func includeButton(_ row: PartsSheetRow, index: Int) -> some View {
        let included = viewModel.isIncluded(row)
        return Button { viewModel.toggle(row) } label: {
            HStack(spacing: 12) {
                Image(systemName: included ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(included ? Palette.acc : Palette.ink2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: PartsWords.quoted(row.opening)).cueFont(.body).foregroundStyle(Palette.ink).lineLimit(1)
                    Text(verbatim: included ? viewModel.chosenTake(row).map { viewModel.takeLine($0, in: row) } ?? "" : PartsWords.notInYourVideo)
                        .cueFont(.footnote)
                        .foregroundStyle(Palette.ink2)
                    if row.isRewritten {
                        Text(verbatim: PartsWords.scriptChanged)
                            .cueFont(.footnote)
                            .foregroundStyle(Palette.warnText)
                            .accessibilityIdentifier("beforeYouEdit.scriptChanged.\(index)")
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(included ? .isSelected : [])
        .accessibilityIdentifier("beforeYouEdit.row.\(index)")
    }

    /// "3 takes ›": the part's takes open in place; nothing for a part with one.
    @ViewBuilder
    private func takesButton(_ row: PartsSheetRow, index: Int) -> some View {
        if row.takes.count > 1 {
            Button { viewModel.toggleTakes(row) } label: {
                HStack(spacing: 2) {
                    Text(verbatim: PartsWords.takes(row.takes.count))
                    Image(systemName: viewModel.expanded == row.id ? "chevron.down" : "chevron.forward").imageScale(.small)
                }
                .cueFont(.footnote, weight: .semibold)
                .foregroundStyle(Palette.ink)
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("beforeYouEdit.takes.\(index)")
        }
    }

    /// At the accessibility sizes Record › goes under the words: beside them it had 74 to 86 pt and split inside its word in every
    /// language ("Rec-ord", "Aufn-ehm-en", 390 × 844 at the largest size, 19/12/2026).
    private func missingRow(_ row: PartsSheetRow, place: ScriptPlace, index: Int) -> some View {
        let stacks = dynamicTypeSize.isAccessibilitySize
        return HStack(alignment: stacks ? .top : .center, spacing: 12) {
            Image(systemName: "circle.dashed").font(.title3).foregroundStyle(Palette.ink2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: PartsWords.quoted(row.opening)).cueFont(.body).foregroundStyle(Palette.ink).lineLimit(1)
                    Text(verbatim: PartsWords.notRecorded).cueFont(.footnote).foregroundStyle(Palette.ink2)
                }
                .accessibilityElement(children: .combine)
                if stacks { recordButton(place, index: index) }
            }
            if !stacks {
                Spacer(minLength: 0)
                recordButton(place, index: index)
            }
        }
    }

    private func recordButton(_ place: ScriptPlace, index: Int) -> some View {
        Button { onRecord(place) } label: {
            HStack(spacing: 2) {
                Text(verbatim: PartsWords.record).lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.forward").imageScale(.small)
            }
            .cueFont(.footnote, weight: .semibold)
            .foregroundStyle(Palette.ink)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("beforeYouEdit.record.\(index)")
    }

    /// A take of a part: a tap picks it, ▶︎ watches it. At the accessibility sizes ▶︎ goes under the words, which keep the row's width (as
    /// Record › does).
    @ViewBuilder
    private func takeRow(_ take: Take, in row: PartsSheetRow) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                chooseButton(take, in: row)
                watchButton(take, in: row).padding(.leading, 36)
            }
        } else {
            HStack(spacing: 8) {
                chooseButton(take, in: row)
                watchButton(take, in: row)
            }
        }
    }

    private func chooseButton(_ take: Take, in row: PartsSheetRow) -> some View {
        let isChosen = viewModel.chosenTake(row)?.id == take.id
        return Button { viewModel.choose(take, in: row) } label: {
            HStack(spacing: 12) {
                Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isChosen ? Palette.acc : Palette.ink2)
                    .accessibilityHidden(true)
                let line = [viewModel.takeLine(take, in: row)] + viewModel.notes(for: take, in: row)
                Text(verbatim: line.joined(separator: " · "))
                    .cueFont(.subheadline)
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
            }
            .padding(.leading, 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("beforeYouEdit.take.\(take.number)")
    }

    /// ▶︎: the take full screen, only what goes in the video for the part.
    private func watchButton(_ take: Take, in row: PartsSheetRow) -> some View {
        Button { viewModel.watch(take, in: row) } label: {
            Image(systemName: "play.circle")
                .font(.title3)
                .foregroundStyle(Palette.ink)
                // In line with "2 takes ›" above it, or with the words it is under.
                .frame(minWidth: Metrics.hitTarget, minHeight: Metrics.hitTarget, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: PartsWords.watch(take)))
        .accessibilityIdentifier("beforeYouEdit.preview.\(take.number)")
    }

    private var editButton: some View {
        Button {
            if let opening = viewModel.opening { onEdit(opening) }
        } label: {
            Text(verbatim: viewModel.editTitle)
        }
        .buttonStyle(CueStudioButtonStyle(variant: .primary, size: .large, expands: true))
        .disabled(!viewModel.canEdit)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .accessibilityIdentifier("beforeYouEdit.edit")
    }
}
