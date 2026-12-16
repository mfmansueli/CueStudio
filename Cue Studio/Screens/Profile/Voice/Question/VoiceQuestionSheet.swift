//
//  VoiceQuestionSheet.swift
//  Cue Studio
//

import SwiftUI

/// The My Cue Voice tip's question sheet (04 §F9): the system's sheet, a grabber, the close button in a glass circle (leading; it counts as
/// "Not now"), "My Cue Voice · ✦ nn%" in the bar, the question as a large title, the answers as an inset-grouped list (one tap is the
/// answer), then "+ Something else" (violet) and "None of these". A list that takes several answers has Save. After an answer it says
/// "Saved · voice nn%" and offers one more question. "What kind of creator are you?" is the editor's own field instead (`VoiceRoleField`: the long
/// list with search and what the videos are for, on one screen), with Save.
struct VoiceQuestionSheet: View {
    @State private var model: VoiceQuestionSheetModel
    @Environment(\.dismiss) private var dismiss
    @Environment(CreatorProfileService.self) private var profile
    @FocusState private var fieldIsFocused: Bool

    init(model: VoiceQuestionSheetModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.question == .example {
                    ScrollView { VoiceExamplesField().padding(Metrics.gutter) }
                } else if model.question == .role, model.savedStrength == nil {
                    kindOfCreator
                } else if let saved = model.savedStrength {
                    savedView(strength: saved)
                } else {
                    list
                }
            }
            .navigationTitle("My Cue Voice")
            .navigationSubtitle("✦ \(model.strength)%")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }.accessibilityIdentifier("sheet.closeButton")
                }
                if savesWithButton {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { model.save() }
                            .disabled(model.question == .role && !profile.profile.hasAnswered(.role))
                            .accessibilityIdentifier("voice.sheet.save")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .cueSheetSurface()
        .onDisappear { model.dismissedWithoutAnswer() }
        .onChange(of: model.shouldClose) { _, shouldClose in
            guard shouldClose else { return }
            Task {
                // The "Saved" shows for a moment, then the sheet goes.
                try? await Task.sleep(for: .milliseconds(900))
                dismiss()
            }
        }
        // A container of its own: the sheet's identifier would otherwise replace its controls'.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("voice.sheet.\(model.question.rawValue)")
    }

    /// Save in the bar: a list that takes several answers, and the kind of creator (a kind and up to two aims).
    private var savesWithButton: Bool {
        guard model.savedStrength == nil else { return false }
        if model.question == .role { return true }
        if case .multiple = model.kind { return true }
        return false
    }

    // MARK: - The question

    private var kindOfCreator: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.title)
                    .cueFont(.title2, weight: .bold)
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("voice.sheet.title")
                VoiceRoleField()
            }
            .padding(Metrics.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var list: some View {
        List {
            Section {
                let somethingElseIndex = model.options.count
                let noneIndex = somethingElseIndex + (model.allowsSomethingElse ? 1 : 0)
                let count = noneIndex + (model.allowsNone ? 1 : 0)
                ForEach(Array(model.options.enumerated()), id: \.element.id) { index, option in
                    answerRow(option, position: CardRowPosition(index: index, count: count))
                }
                if model.allowsSomethingElse { somethingElse(position: CardRowPosition(index: somethingElseIndex, count: count)) }
                if model.allowsNone { noneRow(position: CardRowPosition(index: noneIndex, count: count)) }
            } header: {
                Text(model.title)
                    .cueFont(.title2, weight: .bold)
                    .foregroundStyle(Palette.ink)
                    .textCase(nil)
                    .padding(.bottom, 6)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("voice.sheet.title")
            } footer: {
                if case .multiple(let limit) = model.kind {
                    Text("Pick up to \(limit) · tap again to remove")
                        .cueFont(.footnote)
                        .foregroundStyle(Palette.ink2)
                } else {
                    Text("Change it anytime in Profile › My Cue Voice.")
                        .cueFont(.footnote)
                        .foregroundStyle(Palette.ink2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            if model.question.kind == .freeTextFirst {
                model.showsSomethingElse = true
                fieldIsFocused = true
            }
        }
    }

    private func answerRow(_ option: VoiceOption, position: CardRowPosition) -> some View {
        let isOn = model.isSelected(option)
        return Button {
            Haptics.selection()
            model.choose(option)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label).cueFont(.body).foregroundStyle(Palette.ink)
                    if let detail = option.detail {
                        Text(detail).cueFont(.footnote).foregroundStyle(Palette.ink2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isOn {
                    Image(systemName: "checkmark").cueFont(.body, weight: .semibold).foregroundStyle(Palette.accText)
                }
            }
            .frame(minHeight: Metrics.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("voice.option.\(option.id)")
        .cardRowSurface(Palette.surface2.opacity(0.7), position: position)
    }

    // MARK: - Something else, None of these

    @ViewBuilder
    private func somethingElse(position: CardRowPosition) -> some View {
        if model.showsSomethingElse {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    TextField(String(localized: "Type yours"), text: $model.typed, axis: .vertical)
                        .lineLimit(1...4)
                        .textInputAutocapitalization(.sentences)
                        .focused($fieldIsFocused)
                        .returnSubmits($model.typed) { model.addSomethingElse() }
                        .accessibilityIdentifier("voice.field")
                    Button("Save") { model.addSomethingElse() }
                        .buttonStyle(.cueSecondary(.compact, expands: false))
                        .disabled(model.typed.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("voice.add")
                }
                if let feedback = model.feedback { feedbackView(feedback) }
            }
            .padding(.vertical, 4)
            .cardRowSurface(Palette.surface2.opacity(0.7), position: position)
        } else {
            Button {
                model.showsSomethingElse = true
                fieldIsFocused = true
            } label: {
                Text("+ Something else")
                    .cueFont(.body)
                    .foregroundStyle(Palette.aiText)
                    .frame(maxWidth: .infinity, minHeight: Metrics.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("voice.somethingElse")
            .cardRowSurface(Palette.surface2.opacity(0.7), position: position)
        }
    }

    private func noneRow(position: CardRowPosition) -> some View {
        Button { model.none() } label: {
            Text("None of these")
                .cueFont(.body)
                .foregroundStyle(Palette.ink2)
                .frame(maxWidth: .infinity, minHeight: Metrics.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("voice.sheet.none")
        .cardRowSurface(Palette.surface2.opacity(0.7), position: position)
    }

    @ViewBuilder
    private func feedbackView(_ feedback: VoiceQuestionSheetModel.Feedback) -> some View {
        switch feedback {
        case .message(let text):
            Text(text)
                .cueFont(.footnote)
                .foregroundStyle(Palette.warnText)
                .accessibilityIdentifier("voice.feedback")
        case .typo(let suggestion, let original):
            HStack(spacing: 10) {
                Text("Did you mean “\(suggestion)”?")
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Use “\(suggestion)”") { model.useSuggestion(suggestion) }
                    .buttonStyle(.cueSecondary(.compact, expands: false))
                    .accessibilityIdentifier("voice.typo.use")
                Button("Keep mine") { model.keepTyped(original) }
                    .cueFont(.footnote, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .accessibilityIdentifier("voice.typo.keep")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("voice.feedback")
        }
    }

    // MARK: - Saved

    private func savedView(strength: Int) -> some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Text("Saved · voice \(strength)%")
                .cueFont(.title2, weight: .bold)
                .foregroundStyle(Palette.ink)
                .accessibilityIdentifier("voice.saved")
            if model.canAskMore {
                Button("One more question") { model.askMore() }
                    .buttonStyle(.cuePrimary(.large, expands: false))
                    .accessibilityIdentifier("voice.more")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(Metrics.gutter)
    }
}
