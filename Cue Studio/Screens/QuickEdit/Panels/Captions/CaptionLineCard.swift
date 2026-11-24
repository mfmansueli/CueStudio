//
//  CaptionLineCard.swift
//  Cue Studio
//

import SwiftUI

/// A line in Captions: when it plays ("00:05.2 → 00:07.1 · 1.9s") and what it says, yellow while it plays (with Differentiate Without
/// Color on, a ▶ before its time says it too; VoiceOver hears "Playing"). Picked, it opens for working
/// line by line: the words in a field outlined in yellow (Return goes on to the next line, with the keyboard still up), ‹ 3/12 › to step
/// between lines, Play and delete; More opens Start and End −/+ in tenths, Split, Join next, Line break (a new line where the cursor is, in
/// the same caption) and each word's time (`WordTimingStrip`), and opens by itself on a line whose timing needs a look. A long press on any
/// line offers Play, Select and Delete. While lines are picked together (Captions › Select), a line shows a check circle and a tap puts it
/// in or out; the field and its tools stay closed.
struct CaptionLineCard: View {
    let viewModel: QuickEditViewModel
    let line: CaptionCue
    let cueID: UUID
    let isSelected: Bool
    let isActive: Bool
    let index: Int
    var focusesField: FocusState<Bool>.Binding
    /// Whether the line is picked while picking several (Captions › Select); nil when lines are picked one at a time.
    var isPicked: Bool?

    /// The creator's choice for More; nil follows the line (open when its timing needs a look).
    @State private var moreOverride: Bool?
    /// Where the cursor is in the field: Line break goes there.
    @State private var cursor: TextSelection?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    /// Open by itself on a line whose timing needs a look or with a suggested word to review.
    private var showsMore: Bool {
        moreOverride ?? (line.needsTimingReview || viewModel.captions.expandedLineID == cueID || hasSuggestion)
    }

    private var hasSuggestion: Bool { !line.suggestedEmphasis.isDisjoint(with: line.shownEmphasis) }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let isPicked {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .font(.editorGlyph(EditorGlyph.large, weight: .semibold))
                    .foregroundStyle(isPicked ? Palette.accText : Palette.ink2)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                header
                if isSelected, isPicked == nil {
                    editor
                } else {
                    Text(line.text.isEmpty ? String(localized: "Empty line") : line.text)
                        .font(.system(.subheadline, weight: line.lineStyle?.isEmphasized == true ? .bold : .regular))
                        .foregroundStyle(isActive ? Palette.accText : (line.text.isEmpty ? Palette.ink2 : Palette.ink))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .editorCard(.filled(background))
        .contentShape(.editorCard)
        .onTapGesture {
            if isPicked != nil {
                viewModel.captions.toggleCaptionPick(cueID)
            } else if !isSelected {
                viewModel.captions.pickCaptionLine(cueID, at: line.start)
            }
        }
        .contextMenu {
            if isPicked == nil {
                Button("Play", systemImage: "play.fill") { viewModel.captions.playCaptionLine(start: line.start, end: line.end) }
                Button("Select lines", systemImage: "checkmark.circle") { viewModel.captions.startPickingCaptions(with: cueID) }
                Button("Delete line", systemImage: "trash", role: .destructive) { viewModel.captions.deleteCaptionLine(cueID) }
            }
        }
        .accessibilityElement(children: isSelected && isPicked == nil ? .contain : .combine)
        .accessibilityAddTraits(isSelected || isPicked == true ? .isSelected : .isButton)
        .accessibilityValue(isActive ? Text("Playing") : Text(verbatim: ""))
        .accessibilityIdentifier("edit.captionLine.\(index)")
    }

    private var background: Color {
        if isSelected, isPicked == nil { return Palette.surface2 }
        return isActive ? Palette.Editor.accCard : Palette.Editor.panelCard
    }

    private var header: some View {
        HStack(spacing: 8) {
            // The line under the playhead is the header's yellow; with Differentiate Without Color on, a ▶ says it too.
            if isActive, differentiateWithoutColor {
                Image(systemName: "play.fill")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            // The arrow follows the reading ("←" in Arabic).
            Text(String(
                localized: "\(DurationText.editor(line.start)) → \(DurationText.editor(line.end))",
                comment: "Two moments of the video, from → to: a caption line's start and end, the length before and after Clean Up"
            ))
            Spacer(minLength: 4)
            if let style = line.lineStyle, style.size != .regular {
                Text(style.size.label)
            }
            // A phrase zoom over its words (Select › Zoom).
            if viewModel.captions.phraseZoom(onLine: cueID) != nil {
                Image(systemName: "plus.magnifyingglass")
                    .accessibilityLabel(Text("Zoom on the phrase"))
            }
            // A word Suggest emphasis marked: the list shows where to look, the line's More takes it away.
            if hasSuggestion {
                Label("Suggested", systemImage: "sparkles")
                    .labelStyle(.titleAndIcon)
                    .accessibilityLabel(Text("Suggested emphasis"))
            }
            if line.needsTimingReview {
                HStack(spacing: 4) {
                    Circle().fill(Palette.warn).frame(width: 6, height: 6)
                    Text("Check timing")
                }
                .foregroundStyle(Palette.warnText)
            }
            Text(verbatim: DurationText.tenths(line.end - line.start))
        }
        .font(.system(.caption).monospacedDigit())
        .foregroundStyle(isActive || isSelected ? Palette.accText : Palette.ink2)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(String(localized: "What's said here"), text: Binding(
                get: { viewModel.edit.captions.first { $0.id == cueID }?.text ?? line.text },
                set: { write($0) }
            ), selection: $cursor, axis: .vertical)
            .font(.system(.subheadline))
            .lineLimit(1...4)
            .submitLabel(.next)
            .focused(focusesField)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 42)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.editorInsetRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Metrics.editorInsetRadius, style: .continuous).strokeBorder(Palette.acc, lineWidth: 1.5))
            .accessibilityIdentifier("edit.captionField")
            // On one row when it fits; with large text, More goes under the others so "3/12" and its name read whole.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    stepper
                    playChip
                    moreChip
                    Spacer(minLength: 0)
                    deleteButton
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        stepper
                        playChip
                        Spacer(minLength: 0)
                        deleteButton
                    }
                    moreChip
                }
            }
            if showsMore {
                HStack(spacing: 8) {
                    nudger(String(localized: "Start"), edge: .start)
                    nudger(String(localized: "End"), edge: .end)
                }
                // On one row while the three names fit whole; else Split and Line break on one and Join next under them, and one
                // per row past that ("Mit nächster Zeile verbinden"): a name is never cut (owner, 02/11/2026).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { splitChip; joinChip; breakChip }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) { splitChip; breakChip }
                        joinChip
                    }
                    VStack(alignment: .leading, spacing: 0) { splitChip; joinChip; breakChip }
                }
                WordTimingStrip(viewModel: viewModel, cueID: cueID)
                CaptionEmphasisStrip(viewModel: viewModel, cueID: cueID)
            }
        }
    }

    private var splitChip: some View {
        chip(String(localized: "Split"), identifier: "edit.captionSplit") { viewModel.captions.splitCaptionAtPlayhead(cueID) }
    }

    private var joinChip: some View {
        chip(String(localized: "Join next"), identifier: "edit.captionJoin") { viewModel.captions.joinCaption(cueID) }
    }

    private var breakChip: some View {
        chip(String(localized: "Line break"), identifier: "edit.captionBreak") {
            viewModel.captions.breakCaptionLine(cueID, atCharacter: cursorOffset)
        }
    }

    private var playChip: some View {
        iconChip("play.fill", label: Text("Play"), identifier: "edit.captionPlay") {
            viewModel.captions.playCaptionLine(start: line.start, end: line.end)
        }
    }

    private var moreChip: some View {
        chip(String(localized: "More"), systemImage: showsMore ? "chevron.up" : "ellipsis", identifier: "edit.captionMore") {
            moreOverride = !showsMore
        }
    }

    private var deleteButton: some View {
        Button { viewModel.captions.deleteCaptionLine(cueID) } label: {
            Image(systemName: "trash")
                .font(.editorGlyph(EditorGlyph.row, weight: .semibold))
                .foregroundStyle(Palette.dangerText)
                .frame(width: 36, height: 32)
                .background(Palette.Editor.dangerWash, in: Capsule())
                .frame(minWidth: Metrics.hitTarget, minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Delete line"))
        .accessibilityIdentifier("edit.captionDelete")
    }

    /// The cursor's place in the line's text, in characters; nil when the field has none.
    private var cursorOffset: Int? {
        let text = viewModel.edit.captions.first { $0.id == cueID }?.text ?? line.text
        guard case .selection(let range)? = cursor?.indices, range.lowerBound <= text.endIndex else { return nil }
        return text.distance(from: text.startIndex, to: range.lowerBound)
    }

    /// Typing goes to the line; Return (a new line typed in the field) goes on to the next one with the keyboard still up,
    /// and at the last line puts the keyboard away. A line break the line already has (Caption › Line break) stays: only the
    /// one just typed is Return.
    private func write(_ typed: String) {
        let stored = viewModel.edit.captions.first { $0.id == cueID }?.text ?? line.text
        guard typed.count(where: { $0 == "\n" }) > stored.count(where: { $0 == "\n" }) else {
            viewModel.captions.setCaptionText(cueID, typed)
            return
        }
        viewModel.captions.setCaptionText(cueID, Self.withoutTypedReturn(typed, stored: stored))
        if !viewModel.captions.goToCaptionLine(from: cueID, by: 1, keepsTyping: true) { focusesField.wrappedValue = false }
    }

    /// `typed` without the new line just typed: the first one where it differs from `stored`, else its last.
    static func withoutTypedReturn(_ typed: String, stored: String) -> String {
        var text = Array(typed)
        let shared = zip(text, stored).prefix { $0 == $1 }.count
        if shared < text.count, text[shared] == "\n" {
            text.remove(at: shared)
        } else if let last = text.lastIndex(of: "\n") {
            text.remove(at: last)
        }
        return String(text)
    }

    /// "‹ 3/12 ›": the line before and the one after.
    private var stepper: some View {
        let position = viewModel.captions.captionPosition(of: cueID)
        return HStack(spacing: 0) {
            stepButton("chevron.left", label: Text("Previous line"), identifier: "edit.captionPrev", step: -1)
            Text(verbatim: position.map { "\($0.number)/\($0.total)" } ?? "·")
                .font(.system(.footnote, weight: .semibold).monospacedDigit())
                .foregroundStyle(Palette.ink2)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 36)
                .accessibilityLabel(position.map { Text("Line \($0.number) of \($0.total)") } ?? Text(verbatim: ""))
            stepButton("chevron.right", label: Text("Next line"), identifier: "edit.captionNext", step: 1)
        }
        .frame(height: 32)
        .background(Palette.fill, in: Capsule())
        .frame(minHeight: Metrics.hitTarget)
        // Lines go by time: earlier on the left in every language, like the timeline.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func stepButton(_ symbol: String, label: Text, identifier: String, step: Int) -> some View {
        let isAvailable = viewModel.captions.neighborCaptionLine(of: cueID, by: step) != nil
        return Button {
            viewModel.captions.goToCaptionLine(from: cueID, by: step, keepsTyping: focusesField.wrappedValue)
        } label: {
            Image(systemName: symbol)
                .font(.editorGlyph(EditorGlyph.compact, weight: .bold))
                .frame(width: 34, height: 32)
                .opacity(isAvailable ? 1 : Metrics.disabledOpacity)
                .frame(minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    /// "Start − +": a tenth earlier or later, never over a neighbor.
    private func nudger(_ label: String, edge: TrimHandle) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.system(.footnote))
                .foregroundStyle(Palette.ink2)
            Spacer(minLength: 4)
            nudge("minus", label: edge == .start ? Text("Start earlier") : Text("End earlier"),
                  identifier: "edit.caption\(edge == .start ? "Start" : "End").minus") {
                viewModel.captions.nudgeCaptionLine(cueID, edge: edge, by: -0.1)
            }
            nudge("plus", label: edge == .start ? Text("Start later") : Text("End later"),
                  identifier: "edit.caption\(edge == .start ? "Start" : "End").plus") {
                viewModel.captions.nudgeCaptionLine(cueID, edge: edge, by: 0.1)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 2)
        .frame(height: Metrics.hitTarget)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Metrics.editorInsetRadius, style: .continuous))
    }

    private func nudge(_ symbol: String, label: Text, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.editorGlyph(EditorGlyph.row, weight: .semibold))
                .frame(width: 38, height: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func chip(_ label: String, systemImage: String? = nil, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.editorGlyph(EditorGlyph.mark, weight: .bold)) }
                // A safety net only: the rows stack the chips before a name would not fit (owner, 02/11/2026: no label is ever cut).
                Text(label).font(.system(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(Palette.fill, in: Capsule())
            .frame(minHeight: Metrics.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func iconChip(_ symbol: String, label: Text, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.editorGlyph(EditorGlyph.chip, weight: .bold))
                .frame(width: 40, height: 32)
                .background(Palette.fill, in: Capsule())
                .frame(minWidth: Metrics.hitTarget, minHeight: Metrics.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}
