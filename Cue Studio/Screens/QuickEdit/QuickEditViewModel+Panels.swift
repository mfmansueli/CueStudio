//
//  QuickEditViewModel+Panels.swift
//  Cue Studio
//

import Foundation

/// The panels' headers: the title, and the subtitle that says what the panel changes ("This
/// clip", "Whole video", "Applies to all 8 lines", "Only this title changes").
extension QuickEditViewModel {
    /// ✓: applies (everything already shows live) and closes the panel; Captions opened by Caption style's "Choose words to
    /// emphasize" goes back to Caption style as it was left.
    func closePanel() {
        player.pause()
        if panel == .captions, captions.returnToCaptionStyle() { return }
        panel = nil
    }

    /// How tall the open panel is: Captions grows to the styling panels' height while lines are picked, so the list, its
    /// header and its actions all have room; Voice-over is medium when the take has a script to show.
    var openPanelSize: EditorPanelSize? {
        guard let panel else { return nil }
        if panel == .captions && captions.isPickingCaptions { return .full }
        if panel == .voiceOver && audio.offersNarrationScript { return .medium }
        // Music's Volume has its lowering under the voice too.
        if panel == .volume, selection?.musicID != nil { return .medium }
        // A clip's Advanced (Fade in and Fade out) gets the room to show both whole, not scrolled inside the short panel.
        if panel == .volume, showsAdvanced { return .medium }
        return panel.size
    }

    /// What the open panel's header takes past its one row (`panelHeaderGrowth`): the editor adds it to the panel's height.
    var openPanelHeaderGrowth: CGFloat {
        guard let panel else { return 0 }
        return panelHeaderGrowth[panel] ?? 0
    }

    /// A panel's header says how much taller than its one row it is now (zero when its title is back beside the buttons).
    func noteHeaderGrowth(_ growth: CGFloat, of panel: EditorPanel) {
        guard panelHeaderGrowth[panel, default: 0] != growth else { return }
        panelHeaderGrowth[panel] = growth
    }

    /// The open panel takes all the room but the smallest preview's: a styling panel expanded, or Clean up grown (its own
    /// height, kept apart from the styling panels').
    var panelIsExpanded: Bool {
        guard let panel, panel.isExpandable else { return false }
        return panel == .pauses ? clips.cleanUpIsExpanded : stylePanelIsExpanded
    }

    /// The narration's script is over the preview now: Voice-over open, a script, the switch on, the preview not full screen.
    var showsNarrationScriptOverlay: Bool {
        panel == .voiceOver && audio.showsNarrationScript && !isFullScreen && audio.offersNarrationScript
    }

    /// The safe zone guide is over the preview now: turned on, the video ready, the preview not full screen (it shows the video as
    /// it will be), and neither the narration's script nor a clip's crop over it.
    var showsSafeGuideOverlay: Bool {
        look.showsSafeGuide && isReady && !isFullScreen && panel != .clipCrop && !showsNarrationScriptOverlay
    }

    /// Space plays and pauses, except while a panel with a text field is open.
    var acceptsSpaceToPlay: Bool {
        guard sheet == nil else { return false }
        switch panel {
        case .textStyle?, .captions?: return false
        default: return true
        }
    }

    /// The cut-out creator can be moved on the preview: Background is open with something new behind them, or the panel of a photo
    /// or video shown Behind you (`PersonPlaceLayer`).
    var showsPersonPlace: Bool {
        switch panel {
        case .background?: look.canPlacePerson
        case .media?: selectedMedia?.layout == .behind
        default: false
        }
    }

    func panelTitle(_ panel: EditorPanel) -> String {
        if panel == .textStyle, let text = selectedText { return text.graphic?.kind.label ?? text.role.label }
        if panel == .media, selectedMedia?.layout == .split { return String(localized: "Split screen") }
        return panel.title
    }

    func panelSubtitle(_ panel: EditorPanel) -> String {
        switch panel {
        case .speed, .zoom, .volume, .stabilize, .clipCrop, .clipAnimation: clipSubtitle(panel)
        case .voice: audio.voiceScopeLabel
        case .adjust, .skin, .filters, .background: look.lookSubtitle(for: panel)
        case .pauses: String(localized: "Whole video · marked in yellow")
        case .crop: String(localized: "Whole video · where you post")
        case .captions, .autoCaptions, .captionStyle: captionSubtitle(panel)
        case .textStyle: textStyleSubtitle
        case .voiceOver: String(localized: "From the playhead · video muted")
        case .beats: audio.beatsSubtitle
        case .voiceEffects: audio.voiceEffectsSubtitle
        case .media: mediaSubtitle
        case .mask: maskSubtitle
        case .motion: String(localized: "\(selectedMedia?.kind == .photo ? String(localized: "Photo") : String(localized: "Video")) · how it moves")
        case .blur: blurSubtitle
        case .transition: transitionSubtitle
        case .templates: templatesSubtitle
        }
    }

    /// Where the picked photo or video shows.
    private var mediaSubtitle: String {
        switch selectedMedia?.layout {
        case .split?: splitSubtitle
        case .behind?: String(localized: "Behind you · you stay on top")
        default: String(localized: "On top of the video")
        }
    }

    /// What the open tab of the Templates panel changes.
    private var templatesSubtitle: String {
        switch templatesSection {
        case .templates: String(localized: "Whole video · Undo puts it back")
        case .brand: String(localized: "Your fonts, colors and logo")
        }
    }

    /// "Video · inside shows", or "· outside shows" when inverted.
    private var maskSubtitle: String {
        let kind = selectedMedia?.kind == .photo ? String(localized: "Photo") : String(localized: "Video")
        guard let mask = selectedMedia?.mask else { return String(localized: "\(kind) · pick a shape") }
        return mask.inverted ? String(localized: "\(kind) · outside shows") : String(localized: "\(kind) · inside shows")
    }

    /// "Face · 00:03.0–00:07.0" (where it first shows), or the first step's instruction.
    private var blurSubtitle: String {
        if blur.picking != nil { return String(localized: "Tap a face, or draw an area") }
        guard let region = selectedBlur, let shown = edit.editedSpans(of: region, in: edit.timeline).first else {
            return String(localized: "Hides a face, a plate or a name")
        }
        return "\(region.subject.label) · \(DurationText.editor(shown.start))–\(DurationText.editor(shown.end))"
    }

    private func clipSubtitle(_ panel: EditorPanel) -> String {
        switch panel {
        case .speed:
            let clip = targetClip
            let from = DurationText.editor(clip?.sourceLength ?? 0)
            let to = DurationText.editor(clip?.duration ?? 0)
            return String(localized: "\(clipScope) · \(from) → \(to)")
        case .zoom: return String(localized: "\(clipScope) · camera move")
        case .stabilize: return String(localized: "\(clipScope) · steadies shake")
        case .clipCrop: return String(localized: "\(clipScope) · turn and frame")
        case .clipAnimation: return String(localized: "\(clipScope) · in and out")
        default:
            switch selection {
            case .music(let id):
                guard let music = edit.music.first(where: { $0.id == id }), let span = music.span(inEditOf: edit.editedDuration) else {
                    return String(localized: "Music · under your voice")
                }
                return "\(music.title) · \(DurationText.editor(span.start))–\(DurationText.editor(span.end))"
            case .voiceOver: return String(localized: "Voice-over")
            case .media: return String(localized: "Video · its own volume")
            default: return clipScope
            }
        }
    }

    private func captionSubtitle(_ panel: EditorPanel) -> String {
        switch panel {
        case .autoCaptions: return String(localized: "Cue drafts · fix any word")
        case .captionStyle: return String(localized: "Applies to all \(captions.editedCaptionLines.count) lines")
        default:
            guard edit.showsCaptions else { return String(localized: "Hidden in the video") }
            return String(localized: "\(captions.editedCaptionLines.count) lines · tap one to go")
        }
    }

    /// What the tab on show changes: the look on the scope (Presets, Font, Color), or the picked text's
    /// motion and timing whatever the scope (Motion).
    private var textStyleSubtitle: String {
        // A graphic (arrow, circle, tag) has its own panel and is always changed alone.
        if selectedText?.graphic != nil { return String(localized: "Only this graphic changes") }
        guard overlays.textStyleTabChangesLook else { return String(localized: "Only this text moves") }
        switch overlays.textStyleScope {
        case .selected, .allCaptions:
            switch selectedText?.role ?? .title {
            case .title: return String(localized: "Only this title changes")
            case .subtitle: return String(localized: "Only this subheading changes")
            case .hook: return String(localized: "Only this hook changes")
            case .callout: return String(localized: "Only this callout changes")
            }
        case .allTexts: return String(localized: "All \(overlays.textsStyledAlike.count) texts change together")
        }
    }

    private var transitionSubtitle: String {
        guard let index = selectedJoinIndex else { return "" }
        return String(localized: "Cut at \(DurationText.editor(edit.timeline.editedStart(ofSegmentAt: index)))")
    }

    /// What the split screen panel's tab changes: the layout of every split screen, or this support's framing, sound or part.
    private var splitSubtitle: String {
        if overlays.splitTab == .layout { return String(localized: "Every split screen") }
        if overlays.splitTab == .framing, overlays.selectedArea == .main { return String(localized: "Main video · its recording") }
        return String(localized: "This support")
    }
}

// MARK: - Tucked away (iPhone SE)

extension QuickEditViewModel {
    /// The SE's styling sheet steps aside so the timeline can be reached in one tap, without ✓ (owner, canvas 2 R10 §7.3).
    func tuckPanel() {
        guard panel != nil else { return }
        panelIsTucked = true
    }

    /// The panel comes back as it was left.
    func untuckPanel() {
        panelIsTucked = false
    }
}
