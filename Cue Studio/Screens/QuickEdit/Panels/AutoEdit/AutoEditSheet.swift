//
//  AutoEditSheet.swift
//  Cue Studio
//

import SwiftUI

/// Auto edit over the editor, half height so the preview stays in sight (`QuickEditViewModel+AutoEdit`): the steps to pick and
/// what each does; while it runs, what it is doing and Cancel; after, what each step did, Before | After and Turn off.
///
/// One native form for the three moments, under the title as every editor sheet has it (owner, 17/12/2026: it opened "a bit buggy and not
/// native"): the Auto edit button sits under the list, on the sheet's own night, instead of floating over rows that showed beneath it, the
/// rows start right under the title (no empty band), the run and its result replace the rows in place without the sheet changing kind, the
/// buttons in the rows are the editor's pills (never the system's blue), and at the accessibility text sizes it opens at full height.
struct AutoEditSheet: View {
    @Bindable var viewModel: QuickEditViewModel
    @Bindable var session: AutoEditSession

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(title: String(localized: "Auto edit"), subtitle: subtitle)
                .padding(.horizontal, 16)
                .padding(.top, 8)
            Form {
                switch session.phase {
                case .choosing: choosing
                case .working(let stage): working(stage)
                case .done: results
                }
            }
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 12, for: .scrollContent)
            .listSectionSpacing(.compact)
            if session.phase == .choosing { runButton }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: session.phase)
        .cueSheetChrome()
        // At the accessibility text sizes half a screen holds the title and one row: the sheet opens whole.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(session.isWorking)
        .onDisappear { viewModel.closeAutoEdit() }
    }

    private var subtitle: String {
        switch session.phase {
        case .choosing: String(localized: "A first pass with what you pick. Nothing else changes, and Undo takes it all back.")
        case .working: String(localized: "Nothing changes until it's done.")
        case .done: String(localized: "Check it on the video. Each step can be turned off on its own.")
        }
    }

    // MARK: - Choosing

    @ViewBuilder private var choosing: some View {
        Section {
            Toggle(isOn: binding(.speech)) {
                rowLabel(AutoEditStep.speech.title, viewModel.autoEditSpeechDetail)
            }
            .accessibilityIdentifier("edit.autoEdit.speech")
            Toggle(isOn: binding(.captions)) {
                rowLabel(
                    AutoEditStep.captions.title,
                    viewModel.autoEditCanMakeCaptions
                        ? String(localized: "From your voice, in your caption style")
                        : String(localized: "This video has captions: they stay as they are")
                )
            }
            .disabled(!viewModel.autoEditCanMakeCaptions)
            .accessibilityIdentifier("edit.autoEdit.captions")
            Toggle(isOn: binding(.zoom)) {
                rowLabel(AutoEditStep.zoom.title, String(localized: "A short zoom on lines with a clear number, value or name"))
            }
            .disabled(!viewModel.autoEditCanZoom(session))
            .accessibilityIdentifier("edit.autoEdit.zoom")
            Toggle(isOn: binding(.punchIn)) {
                rowLabel(
                    AutoEditStep.punchIn.title,
                    viewModel.autoEditCanPunchIn
                        ? String(localized: "Every other clip a little closer")
                        : String(localized: "Already on in this video")
                )
            }
            .disabled(!viewModel.autoEditCanPunchIn)
            .accessibilityIdentifier("edit.autoEdit.punchIn")
            if session.isOn(.zoom) || session.isOn(.punchIn) {
                Picker(String(localized: "Zoom"), selection: $session.zoomStrength) {
                    ForEach(PhraseZoom.Strength.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("edit.autoEdit.zoomStrength")
            }
        } footer: {
            Text("No music, effects, styles or other cuts are added.")
                .foregroundStyle(Palette.ink2)
        }
    }

    /// Under the list, not over it: the rows end above the button, never in sight beneath it.
    private var runButton: some View {
        Button(String(localized: "Auto edit"), action: viewModel.runAutoEdit)
            .buttonStyle(.cuePrimary())
            .disabled(session.steps.isEmpty)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .accessibilityIdentifier("edit.autoEdit.run")
    }

    private func binding(_ step: AutoEditStep) -> Binding<Bool> {
        Binding(get: { session.isOn(step) }, set: { session.set(step, on: $0) })
    }

    private func rowLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Palette.ink)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Working

    private func working(_ stage: AutoEditSession.Stage) -> some View {
        Section {
            HStack(spacing: 12) {
                ProgressView()
                Text(stageText(stage))
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("edit.autoEdit.stage")
                PanelButton(
                    label: String(localized: "Cancel"), isCompact: true, identifier: "edit.autoEdit.cancel", action: viewModel.cancelAutoEdit
                )
            }
        }
    }

    private func stageText(_ stage: AutoEditSession.Stage) -> String {
        switch stage {
        case .listening: String(localized: "Listening to the speech…")
        case .captions: String(localized: "Making captions…")
        case .applying: String(localized: "Putting it together…")
        }
    }

    // MARK: - Results

    @ViewBuilder private var results: some View {
        Section {
            Picker(String(localized: "Compare"), selection: Binding(
                get: { session.showsBefore }, set: { viewModel.showAutoEditBefore($0) }
            )) {
                Text("Before").tag(true)
                Text("After").tag(false)
            }
            .pickerStyle(.segmented)
            .disabled(!viewModel.canCompareAutoEdit)
            .accessibilityIdentifier("edit.autoEdit.compare")
        } footer: {
            if !viewModel.canCompareAutoEdit {
                Text("Before and After compare right after the run; Undo still takes it all back.")
                    .foregroundStyle(Palette.ink2)
            }
        }
        Section {
            ForEach(AutoEditStep.allCases) { step in
                resultRow(step)
            }
        }
        Section {
            Button(String(localized: "Run again"), action: viewModel.autoEditAgain)
                .foregroundStyle(Palette.accText)
                .disabled(session.showsBefore)
                .accessibilityIdentifier("edit.autoEdit.again")
        }
    }

    private func resultRow(_ step: AutoEditStep) -> some View {
        HStack(spacing: 12) {
            rowLabel(step.title, viewModel.autoEditResult(step))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("edit.autoEdit.result.\(step.rawValue)")
            if viewModel.autoEditShownRecord?.isOn(step) == true {
                PanelButton(
                    label: String(localized: "Turn off"), isCompact: true, isEnabled: !session.showsBefore,
                    identifier: "edit.autoEdit.off.\(step.rawValue)"
                ) { viewModel.turnOffAutoEditStep(step) }
            }
        }
    }
}
