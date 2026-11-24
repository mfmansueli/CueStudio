//
//  QuickEditViewModel+Timeline.swift
//  Cue Studio
//

import Accessibility
import CoreGraphics
import Foundation

/// The timeline with the playhead fixed in the middle: what it shows (`timelineInput`), and what
/// it does with a scrub, a tap, a pinch and a handle. The player stays the clock: the timeline
/// follows it while it plays and scrubs it while a finger moves the content.
extension QuickEditViewModel {
    // MARK: - What it shows

    /// Every track of the edit, the same `timelineInput` gives the timeline: collapsed, the editor makes room for the video
    /// track and one of them (`TimelineGeometry.collapsedHeight`); with every track out, they share what leaves the video at
    /// least as tall as everything under it (`EditorLayout.openLaneHeight`).
    var timelineLanes: [TimelineLane] {
        let timeline = edit.timeline
        return TimelineGeometry.lanes(
            hasBlurs: edit.blurRegions.contains { !edit.editedSpans(of: $0, in: timeline).isEmpty },
            hasMusic: edit.music.contains { $0.span(inEditOf: edit.editedDuration) != nil },
            hasVoice: edit.voiceOvers.contains { $0.editedSpan(in: timeline) != nil } || audio.recordingStart != nil
        )
    }

    /// Everything the timeline draws, for `heightClass`, each track `openLaneHeight` tall while every track is out. Reads the
    /// playhead only while a voice-over records (its track grows with it).
    func timelineInput(heightClass: EditorHeightClass, openLaneHeight: CGFloat? = nil) -> TimelineGeometry.Input {
        // The clips as drawn: Punch in on cuts says where it lands in their badges.
        let timeline = edit.punchedTimeline
        var input = TimelineGeometry.Input(duration: edit.editedDuration)
        var start: TimeInterval = 0
        input.clips = timeline.segments.map { segment in
            defer { start += segment.duration }
            return TimelineGeometry.ClipInput(
                id: segment.id, start: start, duration: segment.duration,
                // A curve draws its frames at its average pace.
                sourceStart: segment.sourceStart, sourceEnd: segment.sourceEnd,
                speed: segment.speedCurve == nil ? segment.speed : segment.sourceLength / max(0.001, segment.duration),
                sourceID: segment.sourceID, badge: Self.badge(of: segment, background: edit.background(for: segment)), transition: segment.transitionIn,
                orientation: segment.orientation
            )
        }
        input.texts = edit.editedTexts(in: timeline).map { text, span in
            TimelineGeometry.ItemInput(
                id: text.id, span: span, label: text.isEmpty ? text.role.label : text.displayText,
                keyframes: text.keyframes.map { span.start + $0.time }.filter { $0 <= span.end + 0.001 },
                isLocked: edit.lockedLayers.contains(text.id)
            )
        }
        input.media = edit.placedMedia(in: timeline).map { item, span, pieces in
            // The bar's badge shows how it shows with its symbol: the words say only what it is.
            var input = TimelineGeometry.ItemInput(
                id: item.id, span: span,
                label: item.isLogo == true ? String(localized: "Logo") : item.kind == .photo ? String(localized: "Photo") : String(localized: "Video"),
                isLocked: edit.lockedLayers.contains(item.id)
            )
            input.strip = TimelineGeometry.MediaStrip(fileName: item.fileName, isVideo: item.kind == .video, pieces: pieces, layout: item.layout)
            return input
        }
        input.blurs = blurInstances.map { instance in
            TimelineGeometry.ItemInput(
                id: instance.id, span: instance.span, label: instance.label, warnings: instance.warnings, owner: instance.regionID
            )
        }
        input.captions = captions.captionMap.instances.map { line, cueID in
            // A line with a phrase zoom shows the magnifier where its kind's symbol was: the timeline says where the zoom lands.
            TimelineGeometry.ItemInput(
                id: cueID, span: line.span, label: line.text,
                symbol: captions.phraseZoom(onLine: cueID) == nil ? nil : "plus.magnifyingglass"
            )
        }
        input.showsCaptions = edit.showsCaptions
        input.music = edit.music.compactMap { clip in
            clip.span(inEditOf: edit.editedDuration).map {
                TimelineGeometry.ItemInput(
                    id: clip.id, span: $0, label: clip.title, beats: audio.musicBeats(of: clip), isLocked: edit.lockedLayers.contains(clip.id)
                )
            }
        }
        if edit.snapsToBeats { input.beatSnaps = audio.editedBeats }
        input.voiceOvers = edit.voiceOvers.compactMap { clip in
            clip.editedSpan(in: timeline).map {
                TimelineGeometry.ItemInput(
                    id: clip.id, span: $0, label: String(localized: "Voice-over"), isLocked: edit.lockedLayers.contains(clip.id)
                )
            }
        }
        if let start = audio.recordingStart {
            input.recording = TimeSpan(start: start, end: max(start, player.currentTime))
        }
        if panel == .pauses { input.pauses = timelinePauses }
        input.selection = selection
        input.alsoSelected = overlays.textsStyledTogether
        input.selectedJoin = selectedJoinID
        // A styling sheet tucked away on the SE gives the whole timeline back (canvas 2 R10 §7.3).
        input.panelIsOpen = panel != nil && !panelIsTucked
        input.focusedLane = panelIsTucked ? nil : panel?.focusedLane
        // Text style and Caption style keep the ruler and their own track above them, without the video track (R10 §7.3).
        input.panelIsFull = !panelIsTucked && openPanelSize == .full
        input.activeLanes = toolMenu?.lanes ?? []
        input.tracks = tracks
        input.heightClass = heightClass
        input.openLaneHeight = openLaneHeight
        input.reveal = panel == nil ? timelineReveal : nil
        input.pointsPerSecond = TimelineGeometry.basePointsPerSecond * timelineZoom
        return input
    }

    /// "1.5×", "Push in", "Stabilized", "Muted" or "Volume 150%", the clip's own filter and "Adjusted", and the background's style
    /// (the clip's, or its recording's), joined: the yellow badge on a clip, so every effect shows where it is. A clip that plays with
    /// the take's look says nothing of it.
    static func badge(of segment: EditSegment, background: BackgroundEffect? = nil) -> String? {
        var parts: [String] = []
        if let curve = segment.speedCurve {
            parts.append(curve.preset?.label ?? String(localized: "Curve"))
        } else if abs(segment.speed - 1) > 0.001 {
            parts.append(SpeedScale.label(forMultiple: segment.speed))
        }
        if let zoom = segment.zoom { parts.append(zoom.label) }
        if segment.stabilization != nil { parts.append(String(localized: "Stabilized")) }
        if segment.isMuted {
            parts.append(String(localized: "Muted"))
        } else if abs(segment.volume - 1) > 0.001 {
            parts.append(String(localized: "Volume \(PanelValueFormat.percent.text(segment.volume * 100))"))
        }
        if let filter = segment.look?.filter { parts.append(filter.label) }
        if segment.look?.overridesAdjustment == true { parts.append(String(localized: "Adjusted")) }
        if let background { parts.append(background.style.label) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The pauses on the video track while Pauses is open, marked to go or kept.
    var timelinePauses: [TimelineGeometry.PauseInput] {
        clips.pauseCandidates.compactMap { pause in
            guard let span = clips.editedCut(of: pause) else { return nil }
            return TimelineGeometry.PauseInput(id: pause.id, span: span, isMarked: clips.isMarked(pause))
        }
    }

    // MARK: - Zoom

    /// Zoom by pinch, kept between panels; the time under the playhead stays put.
    func setTimelineZoom(_ zoom: CGFloat) {
        timelineZoom = min(max(zoom, TimelineGeometry.zoomRange.lowerBound), TimelineGeometry.zoomRange.upperBound)
    }

    // MARK: - Tapping

    /// Every track out, or the current track alone: a drag up or down on the timeline let go, or ▾ (the timeline settles
    /// there by itself, `TimelineScrollingView`).
    func expandTracks(_ expanded: Bool) {
        tracks.isExpanded = expanded
    }

    /// A tap on the timeline (the system's tap, `TimelineScrollingView`): picks what it lands on, or
    /// lets go on empty space. A track's strip opens (or closes) that track's tools. While Pauses
    /// is open only the pauses answer.
    func tapTimeline(_ hit: TimelineGeometry.Hit?) {
        guard isReady, !audio.isRecordingVoiceOver else { return }
        if panel == .pauses {
            if case .pause(let id) = hit { tapPauseMark(id) }
            return
        }
        if hit == .trackChooser {
            Haptics.light()
            tracks.isExpanded.toggle()
            return
        }
        // Anything but a track's own strip closes the tools it opened.
        if case .lane(let lane)? = hit {
            tapLane(lane)
            return
        }
        toolMenu = nil
        guard let hit else {
            selection = nil
            return
        }
        switch hit {
        case .cover:
            cover.openCoverStudio()
        case .addClip:
            overlays.mediaInsertMode = .sequence
            sheet = .media
        case .pause(let id): tapPauseMark(id)
        case .gap(let id):
            // The track names the photo or video itself: a support's own tools, not its split screen's main video.
            overlays.selectedArea = .support
            pick(.media(id))
        case .join(let id): pickJoin(id)
        case .clip(let id): pick(.clip(id))
        case .item(let kind, let id):
            if kind == .media { overlays.selectedArea = .support }
            Self.selection(of: kind, id).map(pick)
        case .lane, .trackChooser: break
        }
    }

    /// A track's strip: its tools replace the toolbar's (`EditorToolMenu`), and a second tap puts the toolbar back; the captions
    /// and Blur area tracks open the panel their main-bar button opens, and a second tap closes it (owner, 07/11/2026). While
    /// every track is out, a tap chooses the track and puts the others away, and the track comes with its tools open, lit in
    /// its colour (owner, 28/10/2026); under a panel it only chooses. An item picked on another track is let go.
    private func tapLane(_ lane: TimelineLane) {
        if tracks.isExpanded {
            if let item = selection, item.lane != .main, item.lane != lane { selection = nil }
            Haptics.selection()
            tracks.choose(lane)
            guard panel == nil else { return }
            if openPanel(ofLane: lane) { return }
            guard let menu = EditorToolMenu(lane: lane) else { return }
            player.pause()
            selection = nil
            toolMenu = menu
            return
        }
        if lane == .captions || lane == .blur {
            if [.captions, .autoCaptions, .blur].contains(panel) {
                closePanel()
            } else {
                _ = openPanel(ofLane: lane)
            }
            Haptics.selection()
            return
        }
        guard let menu = EditorToolMenu(lane: lane) else { return }
        player.pause()
        selection = nil
        panel = nil
        toolMenu = toolMenu == menu ? nil : menu
        Haptics.selection()
    }

    /// The captions or Blur area track's panel, as its main-bar button opens it; false for the other tracks.
    private func openPanel(ofLane lane: TimelineLane) -> Bool {
        let tool: EditorToolbarTool
        switch lane {
        case .captions: tool = .captions
        case .blur: tool = .blurArea
        default: return false
        }
        player.pause()
        selection = nil
        toolMenu = nil
        perform(tool.action)
        return true
    }

    /// The first of `lanes` the edit has (else the first of them) becomes the timeline's current track, and the others go away.
    func bringTrack(_ lanes: Set<TimelineLane>) {
        var next = tracks
        next.bring(anyOf: TimelineLane.allCases.filter(lanes.contains), in: timelineLanes)
        if next != tracks { tracks = next }
    }

    /// What picking a track item selects (nothing for the voice-over being recorded).
    static func selection(of kind: TimelineGeometry.ItemKind, _ id: UUID) -> EditorSelection? {
        switch kind {
        case .text: .text(id)
        case .media: .media(id)
        case .caption: .caption(id)
        case .music: .music(id)
        case .voiceOver: .voiceOver(id)
        case .blur: .blur(id)
        case .recording: nil
        }
    }

    /// A cut's mark: picks the cut and opens its transitions (tapped again, lets go).
    func pickJoin(_ id: UUID) {
        guard selectedJoinID != id else {
            panel = nil
            return
        }
        Haptics.selection()
        selection = .join(id)
    }

    /// VoiceOver: the playhead to the next cut (or the one before), said with where it landed; the end and the start are
    /// the last stops.
    func jumpToCut(forward: Bool) {
        guard isReady else { return }
        let time = player.currentTime
        let stops = [0] + clips.cuts.map(\.time) + [edit.editedDuration]
        let target = forward ? stops.first { $0 > time + 0.05 } : stops.last { $0 < time - 0.05 }
        guard let target else { return }
        takePlayhead()
        player.pause()
        player.seek(to: target)
        AccessibilityNotification.Announcement(clips.timelineAccessibilityValue).post()
    }

    /// VoiceOver: the transitions of the cut nearest to the playhead.
    func pickNearestJoin() {
        let time = player.currentTime
        guard let nearest = clips.cuts.min(by: { abs($0.time - time) < abs($1.time - time) }) else {
            toast.show(String(localized: "No cuts yet"), kind: .problem)
            return
        }
        takePlayhead()
        player.pause()
        player.seek(to: nearest.time)
        pickJoin(edit.timeline.segments[nearest.index].id)
    }

    /// Picks an item (a locked one says so, with Unlock); a panel that can't work on it closes, one that can stays.
    private func pick(_ item: EditorSelection) {
        Haptics.selection()
        if let panel {
            let keeps = switch panel {
            case .captions: item.captionID != nil
            case .textStyle: item.textID != nil
            case .speed, .zoom, .volume, .stabilize, .voice: item.clipID != nil
            case .blur: item.blurID != nil
            default: false
            }
            if !keeps { self.panel = nil }
        }
        let previous = selection
        selection = item
        sayIfLocked(item, previous: previous)
    }

    /// Marks a pause to go, or to stay.
    /// A Clean up mark on the timeline: its card first, then a second tap switches it (`ClipsViewModel.revealCleanUpMark`).
    func tapPauseMark(_ id: UUID) {
        clips.revealCleanUpMark(id)
    }

    // MARK: - Scrubbing

    /// The content moved under the playhead: the player follows, paused.
    func scrubTimeline(to time: TimeInterval) {
        guard isReady, !audio.isRecordingVoiceOver else { return }
        takePlayhead()
        player.scrub(to: min(max(0, time), edit.editedDuration))
    }

    /// The finger let go of the content.
    func endTimelineScrub() {
        player.endScrub()
    }

    // MARK: - Handles

    /// A handle is held: the drag is one undo step, the player shows the edge.
    func beginTimelineHandle(_ target: TimelineGeometry.HandleTarget, snapTimes: [TimeInterval]) {
        guard isReady, handleDrag == nil else { return }
        takePlayhead()
        player.pause()
        stretchLimitNoticed = false
        // The undo step begins only once the drag holds something: a stale target never leaves a change open.
        defer { if handleDrag != nil { beginChange() } }
        let playhead = player.currentTime
        switch target {
        case .clip(let id, let edge):
            guard let index = edit.timeline.index(ofSegment: id) else { return }
            let segment = edit.timeline.segments[index]
            let start = edit.timeline.editedStart(ofSegmentAt: index)
            handleDrag = TimelineHandleDrag(
                target: target, playhead: playhead, edgeTime: edge == .start ? start : start + segment.duration,
                clipSpan: segment.span, clipSpeed: segment.speed, bar: nil, snapTimes: snapTimes
            )
        case .item(let kind, let id, let edge):
            guard let bar = timelineBar(kind, id) else { return }
            let own = [bar.span.start, bar.span.end]
            handleDrag = TimelineHandleDrag(
                target: target, playhead: playhead, edgeTime: edge == .start ? bar.span.start : bar.span.end,
                clipSpan: nil, clipSpeed: 1, bar: bar,
                snapTimes: snapTimes.filter { time in !own.contains { abs($0 - time) < 0.000_1 } }
            )
        case .move(let kind, let id):
            guard let bar = timelineBar(kind, id) else { return }
            let own = [bar.span.start, bar.span.end]
            handleDrag = TimelineHandleDrag(
                target: target, playhead: playhead, edgeTime: bar.span.start, clipSpan: nil, clipSpeed: 1, bar: bar,
                snapTimes: snapTimes.filter { time in !own.contains { abs($0 - time) < 0.000_1 } }
            )
        }
    }

    /// Moves the held edge by `offset` edited seconds (the finger's travel over the zoom). Returns
    /// the bubble's text and, for a clip's left handle, how far the content must stay shifted so
    /// the clip's frames don't move under the finger.
    @discardableResult
    func moveTimelineHandle(by offset: TimeInterval) -> (label: String, compensation: TimeInterval) {
        guard let drag = handleDrag else { return ("", 0) }
        let pps = TimelineGeometry.basePointsPerSecond * timelineZoom
        if case .move = drag.target { return moveHeldItem(drag, by: offset, pointsPerSecond: pps) }
        var edge = drag.edgeTime + offset
        if let snap = TimelineSnapping.snapped(edge, to: drag.snapTimes, pointsPerSecond: pps) {
            if abs(snap - (lastHandleSnap ?? -1)) > 0.000_1 { Haptics.snap() }
            lastHandleSnap = snap
            edge = snap
        } else {
            lastHandleSnap = nil
        }
        switch drag.target {
        case .clip(let id, let side):
            guard let span = drag.clipSpan else { return ("", 0) }
            // Every move starts from the clip as it was: the drag is absolute.
            let sourceTime = side == .start
                ? span.start + (edge - drag.edgeTime) * drag.clipSpeed
                : span.end + (edge - drag.edgeTime) * drag.clipSpeed
            var timeline = edit.timeline
            if let index = timeline.index(ofSegment: id) {
                var restored = timeline.segments[index]
                restored.sourceStart = span.start
                restored.sourceEnd = span.end
                timeline.replaceSegment(restored)
            }
            timeline.trimSegment(id: id, edge: side, toSource: sourceTime)
            if timeline != edit.timeline { commit(timeline) }
            guard let index = edit.timeline.index(ofSegment: id) else { return ("", 0) }
            let segment = edit.timeline.segments[index]
            let start = edit.timeline.editedStart(ofSegmentAt: index)
            player.scrub(to: side == .start ? start : max(start, start + segment.duration - 0.03))
            let compensation = side == .start ? -(segment.sourceStart - span.start) / drag.clipSpeed : 0
            return (DurationText.tenths(segment.duration), compensation)
        case .move:
            return ("", 0)
        case .item(_, _, let side):
            guard let bar = drag.bar else { return ("", 0) }
            let layerEdge: LayerEdge = side == .start ? .start : .end
            resizeBar(bar, edge: layerEdge, to: edge)
            guard let now = layerBarForDrag(bar) else { return ("", 0) }
            let edgeNow = side == .start ? now.span.start : now.span.end
            player.scrub(to: min(edgeNow, max(0, edit.editedDuration - 0.03)))
            // A line held by its neighbor or its clip's cut says which, by the handle; one tap of the haptic per gesture.
            if let room = captionStretchRoom(for: bar), room.holds(layerEdge, at: edge), let hint = room.hint(for: layerEdge) {
                if !stretchLimitNoticed {
                    stretchLimitNoticed = true
                    Haptics.soft()
                    AccessibilityNotification.Announcement(hint).post()
                }
                return (hint, 0)
            }
            return (DurationText.editor(edgeNow) + " · " + DurationText.tenths(now.span.duration), 0)
        }
    }

    /// The finger lifted: one undo step, and the playhead goes back where it was. A caption line moved off its voice says so.
    func endTimelineHandle() {
        guard let drag = handleDrag else { return }
        handleDrag = nil
        lastHandleSnap = nil
        stretchLimitNoticed = false
        clips.updateCurveSoundStepping()
        // A caption line moved off its voice asks for a timing check, in the same step.
        if case .move(.caption, let line) = drag.target, let bar = drag.bar { captions.noteMovedOffTheVoice(line: line, from: bar.span) }
        endChange()
        player.endScrub()
        player.seek(to: min(drag.playhead, edit.editedDuration))
    }

    // MARK: - Private

    /// The picked item moved by `offset`, its length kept: its start, or else its end, sticks to cuts and edges nearby.
    private func moveHeldItem(
        _ drag: TimelineHandleDrag, by offset: TimeInterval, pointsPerSecond pps: CGFloat
    ) -> (label: String, compensation: TimeInterval) {
        guard let bar = drag.bar else { return ("", 0) }
        let length = bar.span.duration
        var start = drag.edgeTime + offset
        var snapped: TimeInterval?
        if let snap = TimelineSnapping.snapped(start, to: drag.snapTimes, pointsPerSecond: pps) {
            start = snap
            snapped = snap
        } else if let snap = TimelineSnapping.snapped(start + length, to: drag.snapTimes, pointsPerSecond: pps) {
            start = snap - length
            snapped = snap
        }
        if let snapped, abs(snapped - (lastHandleSnap ?? -1)) > 0.000_1 { Haptics.snap() }
        lastHandleSnap = snapped
        moveBar(bar, toStart: start)
        guard let now = layerBarForDrag(bar) else { return ("", 0) }
        player.scrub(to: min(now.span.start, max(0, edit.editedDuration - 0.03)))
        return (DurationText.editor(now.span.start), 0)
    }

    /// The bar of a timeline item (`TimelineGeometry.Item`), as it is now; nil for the voice-over being recorded.
    func timelineBar(_ kind: TimelineGeometry.ItemKind, _ id: UUID) -> LayerBar? {
        switch kind {
        case .text: textBars.first { $0.id == id }
        case .media: mediaBars.first { $0.id == id }
        case .caption: captionBars.first { captions.captionCueID(forLine: $0.id) == id }
        case .music: audio.musicBars.first { $0.id == id }
        case .voiceOver: voiceOverBars.first { $0.id == id }
        case .blur: blurBars.first { $0.id == id }
        case .recording: nil
        }
    }

    /// The bar of the item being dragged, as it is now.
    private func layerBarForDrag(_ bar: LayerBar) -> LayerBar? {
        switch bar.kind {
        case .text: textBars.first { $0.id == bar.id }
        case .media: mediaBars.first { $0.id == bar.id }
        case .caption:
            captionBars.first { captions.captionCueID(forLine: $0.id) == captions.captionCueID(forLine: bar.id) }
        case .music: audio.musicBars.first { $0.id == bar.id }
        case .voiceOver: voiceOverBars.first { $0.id == bar.id }
        case .blur: blurBars.first { $0.id == bar.id }
        }
    }
}
