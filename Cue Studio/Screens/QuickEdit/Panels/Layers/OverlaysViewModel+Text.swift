//
//  OverlaysViewModel+Text.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// Text: titles, subtitles, hooks and callouts over the video, in the project's style (Clean
/// until one is picked). Added at the playhead for the role's length, then written, restyled,
/// dragged on the preview and moved or stretched on the text track. Every change is an undo step;
/// a drag or the text sheet is one.
extension OverlaysViewModel {
    /// Adds a text at the playhead, selects it and opens it for writing.
    func addText(_ role: TextOverlayRole) {
        guard isReady else { return }
        player.pause()
        let span = placement(at: player.currentTime, length: role.defaultDuration)
        let pinned = edit.pin(span)
        var text = startingText(role, span: pinned.span)
        text.clipAnchor = pinned.anchor
        change { $0.texts.append(text) }
        selectedTextID = text.id
        editingTextID = text.id
    }

    /// A new text of `role` as it starts on this video: the default style the creator picked, else the video's (`TakeEdit.newText`).
    /// Text's Reset puts a text's look back to this.
    func startingText(_ role: TextOverlayRole, span: TimeSpan) -> TextOverlay {
        if let start = defaultTextStart { return TextOverlay(role: role, look: start.look, preset: start.preset, span: span) }
        return edit.newText(role, span: span)
    }

    /// Text menu › Title, Subtitle, Hook or Callout: adds it at the playhead, picks it and opens
    /// Text style with the keyboard up.
    func addStyledText(_ role: TextOverlayRole) {
        addText(role)
        editingTextID = nil
        toolMenu = nil
        textStyleScope = .selected
        panel = .textStyle
        focusesTextField = true
    }

    // MARK: - Graphics

    /// Text menu › Arrow, Circle or Tag: a graphic in the middle of the video at the playhead, for three seconds, picked, with its
    /// panel open. A tag starts as "NEW".
    func addGraphic(_ kind: CoverItemKind) {
        guard isReady else { return }
        player.pause()
        let span = placement(at: player.currentTime, length: 3)
        let pinned = edit.pin(span)
        var text = edit.newText(.callout, span: pinned.span)
        text.clipAnchor = pinned.anchor
        text.graphic = TextGraphic(kind: kind)
        text.color = kind.defaultColor
        text.size = TextGraphic.baseSize
        text.center = .center
        text.text = switch kind {
        case .tag: String(localized: "NEW", comment: "Default words of a tag on a cover")
        case .handle: session.creatorHandle
        case .arrow, .circle: ""
        }
        text.isUppercase = false
        change { $0.texts.append(text) }
        selectedTextID = text.id
        toolMenu = nil
        textStyleScope = .selected
        panel = .textStyle
        toast.show(String(localized: "\(kind.label) added · drag it on the video"))
    }

    /// A graphic turned to `degrees` (one undo step per drag of the slider).
    func setGraphicRotation(_ id: UUID, degrees: Double) {
        updateText(id, key: "graphicTurn.\(id)") { text in
            text.graphic?.rotation = degrees * .pi / 180
        }
    }

    /// A copy of the text a little lower, picked.
    func duplicateText(_ id: UUID) {
        guard let original = edit.texts.first(where: { $0.id == id }) else { return }
        var copy = original
        copy.id = UUID()
        copy.center = OverlayPoint(x: original.center.x, y: min(0.9, original.center.y + 0.08)).clamped
        copy.keyframes = original.keyframes.map { keyframe in
            var moved = keyframe
            moved.id = UUID()
            moved.center = OverlayPoint(x: keyframe.center.x, y: min(0.9, keyframe.center.y + 0.08)).clamped
            return moved
        }
        change { $0.texts.append(copy) }
        selection = .text(copy.id)
        sayUndoable(String(localized: "Text duplicated"))
    }

    func updateText(_ id: UUID, key: String? = nil, _ update: (inout TextOverlay) -> Void) {
        change(key: key) { snapshot in
            guard let index = snapshot.texts.firstIndex(where: { $0.id == id }) else { return }
            update(&snapshot.texts[index])
            // Other words or another face: its lines keep their room and its longest word stays whole.
            snapshot.texts[index] = TextOverlayRenderer.fitted(snapshot.texts[index])
        }
    }

    func deleteText(_ id: UUID) {
        change { $0.texts.removeAll { $0.id == id } }
        Haptics.delete()
        if editingTextID == id { editingTextID = nil }
        sayUndoable(String(localized: "Text deleted"))
    }

    /// Where the text plays (edited seconds); nil when none of it does.
    func editedSpan(ofText id: UUID) -> TimeSpan? {
        edit.texts.first { $0.id == id }.flatMap { TakeEdit.editedSpan($0.span, anchor: $0.clipAnchor, in: edit.timeline) }
    }

    /// Texts showing at the playhead, for the preview's handles.
    var visibleTexts: [TextOverlay] {
        let time = player.currentTime
        return edit.texts.filter { text in
            guard let span = TakeEdit.editedSpan(text.span, anchor: text.clipAnchor, in: edit.timeline) else { return false }
            return span.contains(time) || (abs(time - edit.editedDuration) < 0.001 && abs(span.end - time) < 0.001)
        }
    }

    /// How wide the frame `text` is drawn on is, in the video's pixels (a text its keyframes enlarge is drawn larger). Its
    /// lines are measured and broken there, never on the preview's few points: many faces draw small letters wider, so there
    /// they can break elsewhere.
    func drawnFrameWidth(of text: TextOverlay) -> CGFloat {
        let width = recordingSizes[nil].map { EditFraming.cropRect(uprightSize: $0, edit: edit).width } ?? 0
        // A recording whose size can't be read: as most are.
        return (width > 0 ? width : 1080) * TextOverlayRenderer.drawnScale(for: text)
    }

    /// The text's box on a preview of `size` (from the top left), measured on the video's own frame, as the export draws it.
    func frame(ofText text: TextOverlay, in size: CGSize) -> CGRect {
        let drawnWidth = drawnFrameWidth(of: text)
        let drawn = TextOverlayRenderer.size(for: text, frameWidth: drawnWidth)
        var box = CGSize(width: drawn.width * size.width / drawnWidth, height: drawn.height * size.width / drawnWidth)
        var center = text.center.clamped
        if !text.keyframes.isEmpty {
            // Where its keyframes have it at the playhead.
            let state = motionState(of: .text(text.id))
            center = state.center.clamped
            box = CGSize(width: box.width * CGFloat(state.scale), height: box.height * CGFloat(state.scale))
        }
        return CGRect(
            x: CGFloat(center.x) * size.width - box.width / 2,
            y: CGFloat(center.y) * size.height - box.height / 2,
            width: box.width, height: box.height
        )
    }

    /// A stretch of `length` seconds from `start`, inside the edit: moved back when it would run
    /// past the end.
    func placement(at start: TimeInterval, length: TimeInterval) -> TimeSpan {
        let total = edit.editedDuration
        let length = min(length, total)
        let from = max(0, min(start, total - length))
        return TimeSpan(start: from, end: from + length)
    }
}

// MARK: - Comment card

extension OverlaysViewModel {
    /// The audience comment the take's script answers, if it does.
    var commentForCard: ScriptComment? { library.script(id: take.scriptID)?.comment }

    /// The comment as a card for the first seconds: a paper-white pill with dark type, high on the frame (Text menu ›
    /// Comment). It is an ordinary text afterwards: restyle, move or delete it like any other.
    func addCommentCard() {
        guard isReady, let comment = commentForCard else { return }
        player.pause()
        let span = placement(at: 0, length: 4)
        let pinned = edit.pin(span)
        var text = edit.newText(.callout, span: pinned.span)
        text.text = comment.cardText
        text.clipAnchor = pinned.anchor
        var look = TextLook(
            font: .dmSans, weight: .semibold, sizeScale: 0.75, color: .offBlack, background: .pill, backgroundColor: .paper, hasShadow: true
        )
        look.alignment = .leading
        look.apply(to: &text)
        text.preset = nil
        text.center = OverlayPoint(x: 0.5, y: 0.2).clamped
        change { $0.texts.append(text) }
        selectedTextID = text.id
        toolMenu = nil
    }
}
