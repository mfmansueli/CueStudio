//
//  LookViewModel+Background.swift
//  Cue Studio
//

import Foundation
import PhotosUI
import SwiftUI

/// Background: blur the creator's background, or put a color or a photo behind them, found by
/// Vision on the iPhone or by a green or blue screen (a chroma key). It belongs to a recording: the
/// one under the playhead (the take, or another take or video of a montage), on every section of
/// it, unless a clip sets its own (opened from a picked clip, `LookViewModel+ClipScope`). Every
/// change is an undo step; a slider is one. The recording itself never changes.
extension LookViewModel {
    /// The recording under the playhead: nil for the take. Under a reversed clip, the recording it plays backwards
    /// (`TakeEdit.backgroundRecording`).
    var backgroundSourceID: UUID? {
        let segments = edit.timeline.segments
        guard !segments.isEmpty else { return nil }
        return edit.backgroundRecording(of: segments[edit.timeline.segmentIndex(atEdited: player.currentTime)].sourceID)
    }

    /// The settings the panel shows, kept even while Original: the picked clip's own, or its
    /// recording's where the clip sets none, when Background is changing a clip; else the recording's
    /// under the playhead.
    var currentBackground: BackgroundEffect {
        if let clip = lookClip { return clip.look?.background ?? inheritedBackground(of: clip) }
        return edit.backgroundSettings(of: backgroundSourceID)
    }

    /// What a clip's recording does to its background, which the clip shows through until it sets
    /// its own.
    private func inheritedBackground(of clip: EditSegment) -> BackgroundEffect {
        edit.backgroundSettings(of: clip.sourceID)
    }

    /// Where a change of Background goes now: the picked clip's own (opened from it), else the recording under the playhead.
    var backgroundTarget: BackgroundTarget {
        lookClip.map { .clip($0.id) } ?? .recording(backgroundSourceID)
    }

    /// The picked clip sets its own background.
    var clipOverridesBackground: Bool {
        lookClip?.look?.background != nil
    }

    /// The panel's subtitle: what it changes, and what is behind the creator now ("Clip 2 of 3 · Blur behind you").
    var backgroundSubtitle: String {
        let scope = lookClip == nil ? String(localized: "Whole video") : clipScope
        return String(localized: "\(scope) · \(Self.backgroundSummary(of: currentBackground))")
    }

    /// What is behind the creator, in a few words: Original, or the background and how it's cut out.
    static func backgroundSummary(of effect: BackgroundEffect) -> String {
        switch (effect.style, effect.cutout) {
        case (.original, _): String(localized: "As recorded")
        case (.image, _) where effect.imageFileName == nil: String(localized: "No photo chosen yet")
        case (.blur, .person): String(localized: "Blur behind you")
        case (.color, .person): String(localized: "Color behind you")
        case (.image, .person): String(localized: "Image behind you")
        case (.blur, .colorKey): String(localized: "Blur on the green or blue screen")
        case (.color, .colorKey): String(localized: "Color on the green or blue screen")
        case (.image, .colorKey): String(localized: "Image on the green or blue screen")
        }
    }

    /// The rule of the panel's scope, when there is one to tell: a clip with its own background, or a clip showing the take's. The
    /// whole video's clips that keep their own say so under the header (`clipsKeepingTheirOwnInPanel`).
    var backgroundScopeNote: String? {
        if lookClip != nil {
            return clipOverridesBackground
                ? String(localized: "This clip has its own background.")
                : String(localized: "Shows the whole video's background. A change here is for this clip only.")
        }
        return nil
    }

    /// The green or blue screen's Tolerance, Edge or Spill was moved from where it starts.
    var backgroundKeyIsAdjusted: Bool {
        let key = currentBackground.key, start = ChromaKey.green
        return abs(key.tolerance - start.tolerance) > 0.001 || abs(key.softness - start.softness) > 0.001 || abs(key.spill - start.spill) > 0.001
    }

    /// Reset on a clip has something to take off: a background it shows (its own, or its recording's).
    var canResetClipBackground: Bool {
        lookClip != nil && currentBackground.isActive
    }

    /// The clip as recorded behind the creator, whatever its recording has (Original of its own when the recording has a
    /// background). Picking the recording's background on it again follows it.
    func resetClipBackground() {
        guard let clip = lookClip else { return }
        let recordingHasOne = inheritedBackground(of: clip).isActive
        updateClipLook { $0.background = recordingHasOne ? BackgroundEffect() : nil }
    }

    /// Asks once whether this iPhone can find people in video.
    func checkBackgroundSupport() async {
        guard canFindPeople == nil else { return }
        canFindPeople = await BackgroundSupport.canFindPeople()
    }

    /// Changes the background of the recording under the playhead (one undo step, or part of the
    /// gesture's).
    func updateBackground(_ update: (inout BackgroundEffect) -> Void) {
        let id = backgroundSourceID
        var effect = currentBackground
        update(&effect)
        effect.blur = min(max(effect.blur, BackgroundEffect.blurRange.lowerBound), BackgroundEffect.blurRange.upperBound)
        effect.key.tolerance = min(max(effect.key.tolerance, 0), 1)
        effect.key.softness = min(max(effect.key.softness, 0), 1)
        effect.key.spill = min(max(effect.key.spill, 0), 1)
        if let clip = lookClip {
            // The clip's own; one that comes to be what its recording has goes, so it inherits again.
            updateClipLook { $0.background = effect == inheritedBackground(of: clip) ? nil : effect }
            return
        }
        var changed = edit
        changed.setBackground(effect, for: id)
        let backgrounds = changed.backgrounds
        change { $0.backgrounds = backgrounds }
    }

    func setBackgroundStyle(_ style: BackgroundStyle) {
        updateBackground { $0.style = style }
    }

    func setBackgroundCutout(_ cutout: BackgroundCutout) {
        updateBackground { $0.cutout = cutout }
    }

    /// The key color from a picked color (sRGB).
    func setKeyColor(red: Double, green: Double, blue: Double) {
        updateBackground { $0.key = $0.key.keying(red: red, green: green, blue: blue) }
    }

    /// Copies the picked photo in and puts it behind the creator, where it was asked for: the clip or recording is kept from the
    /// start, so closing the panel, picking another clip or moving the playhead while it downloads never puts it elsewhere.
    func importBackgroundImage(_ item: PhotosPickerItem) async {
        guard isReady, !isImportingBackground else { return }
        let target = backgroundTarget
        isImportingBackground = true
        defer { isImportingBackground = false }
        do {
            let imported = try await importPicked(item)
            guard imported.kind == .photo, !isClosed else {
                EditMediaFiles.remove([imported.fileName])
                if !isClosed { toast.show(String(localized: "Can't add this file"), kind: .problem) }
                return
            }
            setBackgroundImage(imported.fileName, on: target)
        } catch is CancellationError {
            // Cancel on the pill, or the editor closed: nothing to say.
        } catch {
            noteFailure(error, "importBackground")
            toast.show(EditorErrorMessage.text(for: error, otherwise: String(localized: "Can't add this file")), kind: .problem)
        }
    }

    /// Puts a photo already in the edit's media behind the creator: on `target` (by default where Background writes now), as one
    /// undo step. A clip that went meanwhile gets nothing, and says so.
    func setBackgroundImage(_ fileName: String, on target: BackgroundTarget? = nil) {
        switch target ?? backgroundTarget {
        case .clip(let id):
            guard let clip = edit.timeline.segment(id: id) else {
                EditMediaFiles.remove([fileName])
                toast.show(String(localized: "The clip is gone · Pick the photo again"), kind: .problem)
                return
            }
            importedFiles.insert(fileName)
            var effect = clip.look?.background ?? inheritedBackground(of: clip)
            effect.imageFileName = fileName
            effect.style = .image
            changeEdit { edit in
                guard var segment = edit.timeline.segment(id: id) else { return }
                var look = segment.look ?? ClipLook()
                look.background = effect
                segment.look = look.normalized
                edit.timeline.replaceSegment(segment)
            }
        case .recording(let sourceID):
            importedFiles.insert(fileName)
            var effect = edit.backgrounds.first { $0.sourceID == sourceID }?.effect ?? BackgroundEffect()
            effect.imageFileName = fileName
            effect.style = .image
            changeEdit { $0.setBackground(effect, for: sourceID) }
        }
    }
}
