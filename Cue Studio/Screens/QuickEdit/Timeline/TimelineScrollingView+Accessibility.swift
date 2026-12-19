//
//  TimelineScrollingView+Accessibility.swift
//  Cue Studio
//

import UIKit

/// The timeline for VoiceOver, Switch Control and Voice Control: the view draws everything itself, so it hands them its parts one by one.
///
/// - **Timeline** (`edit.timeline`), the whole view: adjustable, a swipe up or down moves the playhead a second (a frame's precision is ‹ › under
///   the preview), and its value says the clip and the playhead; double-tapped it picks the clip at the playhead; its actions jump between cuts,
///   pick that clip or the nearest cut's transition, and zoom.
/// - **▾** (All tracks), while the tracks can come out: selected while every track is out.
/// - **+** (Add photo or video), the square over the end of the video track (`TimelineAddView`).
/// - **Every bar** on the tracks shown (`TimelineBar`), off screen ones too, as a list's rows are: "Music, Quiet Hours, 00:04.0 to 00:21.0". Each
///   is where it is drawn (held inside the tracks' strip when it is scrolled away, so VoiceOver's outline stays on the timeline), double-tapped
///   it is picked as a tap picks it (its tools, Volume, Replace, Delete…, take the toolbar), and its actions move it as a finger drags it
///   (`TimelineBarMove`). Voice Control answers to what it says and what it is.
/// - An empty track's hint ("Tap to add text"), which opens that track's tools.
extension TimelineScrollingView {
    override var accessibilityElements: [Any]? {
        get { accessibilityChildren() }
        set { _ = newValue }
    }

    // MARK: - The parts

    private func accessibilityChildren() -> [Any] {
        var parts: [TimelineAccessibilityElement] = [scrubPart()]
        var kept: Set<String> = ["timeline"]
        if let geometry {
            if let chooser = geometry.chooser {
                parts.append(chooserPart(chooser))
                kept.insert("chooser")
            }
            if addReach?.intersects(bounds) == true {
                parts.append(addPart())
                kept.insert("add")
            }
            let bars = accessibilityBars ?? geometry.bars
            accessibilityBars = bars
            for bar in bars {
                let key = "bar.\(bar.kind.rawValue).\(bar.id.uuidString)"
                parts.append(barPart(bar, key: key))
                kept.insert(key)
            }
            for ghost in geometry.ghosts {
                let key = "hint.\(ghost.lane.lane.rawValue)"
                parts.append(hintPart(ghost, key: key))
                kept.insert(key)
            }
        }
        accessibilityParts = accessibilityParts.filter { kept.contains($0.key) }
        return parts
    }

    private func part(_ key: String) -> TimelineAccessibilityElement {
        if let part = accessibilityParts[key] { return part }
        let part = TimelineAccessibilityElement(accessibilityContainer: self)
        accessibilityParts[key] = part
        return part
    }

    /// The playhead's timeline: the whole view.
    private func scrubPart() -> TimelineAccessibilityElement {
        let part = part("timeline")
        guard part.accessibilityIdentifier == nil else { return part }
        part.accessibilityIdentifier = "edit.timeline"
        part.accessibilityLabel = String(localized: "Timeline")
        part.accessibilityTraits = .adjustable
        part.frameInTimeline = { [weak self] in self?.bounds ?? .zero }
        part.currentValue = { [weak self] in self?.actions.accessibilityValue() }
        part.onIncrement = { [weak self] in self?.actions.nudge(1) }
        part.onDecrement = { [weak self] in self?.actions.nudge(-1) }
        // Double-tapped (or Voice Control's "Tap Timeline"): the clip at the playhead, as "Select this clip" does.
        part.onActivate = { [weak self] in
            self?.actions.selectClipAtPlayhead()
            return self != nil
        }
        part.accessibilityCustomActions = [
            action(String(localized: "Next cut")) { $0.actions.jumpToCut(true) },
            action(String(localized: "Previous cut")) { $0.actions.jumpToCut(false) },
            action(String(localized: "Select this clip")) { $0.actions.selectClipAtPlayhead() },
            action(String(localized: "Transition at the nearest cut")) { $0.actions.pickNearestCut() },
            action(String(localized: "Zoom in")) { $0.zoomStep(by: 1.6) },
            action(String(localized: "Zoom out")) { $0.zoomStep(by: 1 / 1.6) },
        ]
        return part
    }

    /// ▾ beside the current track's icon: every track out, or the current one alone.
    private func chooserPart(_ chooser: TimelineGeometry.Chooser) -> TimelineAccessibilityElement {
        let part = part("chooser")
        part.accessibilityIdentifier = "edit.timeline.allTracks"
        part.accessibilityLabel = String(localized: "All tracks", comment: "VoiceOver: the timeline's ▾, which brings every track out (selected while they are out)")
        part.accessibilityTraits = chooser.isExpanded ? [.button, .selected] : .button
        part.frameInTimeline = { [weak self] in
            guard let self, let hit = self.geometry?.chooser?.hitFrame else { return .zero }
            let shown = self.shownFrame(ofContent: hit)
            return self.withReach(CGRect(x: hit.minX, y: shown.minY, width: hit.width, height: hit.height).intersection(self.tracksArea(fromX: 0)))
        }
        part.onActivate = { [weak self, weak part] in
            guard let self else { return false }
            self.actions.tap(.trackChooser)
            // The bars of the tracks that came out (or went) are new: VoiceOver stays on ▾.
            UIAccessibility.post(notification: .layoutChanged, argument: part)
            return true
        }
        return part
    }

    /// "+": its menu (Camera, Photos, Files, Your takes).
    private func addPart() -> TimelineAccessibilityElement {
        let part = part("add")
        part.accessibilityIdentifier = "edit.timeline.add"
        part.accessibilityLabel = String(localized: "Add photo or video")
        part.accessibilityTraits = .button
        part.frameInTimeline = { [weak self] in
            guard let self, let reach = self.addReach else { return .zero }
            return self.withReach(reach.intersection(self.bounds))
        }
        part.onActivate = { [weak self] in
            self?.openAddMenu()
            return self != nil
        }
        return part
    }

    private func barPart(_ bar: TimelineBar, key: String) -> TimelineAccessibilityElement {
        let part = part(key)
        part.accessibilityLabel = bar.label
        part.accessibilityUserInputLabels = bar.inputLabels
        part.accessibilityValue = bar.value
        part.accessibilityTraits = bar.isSelected ? [.button, .selected] : .button
        part.accessibilityIdentifier = "edit.timeline.bar.\(bar.kind.rawValue)"
        let frame = bar.frame
        part.frameInTimeline = { [weak self] in
            guard let self else { return .zero }
            return self.withReach(self.reachableFrame(ofContent: frame), inside: self.trackBand(ofContent: frame))
        }
        part.onActivate = { [weak self] in
            self?.actions.tap(.item(bar.kind, bar.pickedID))
            return self != nil
        }
        part.currentActions = { [weak self] in
            guard let self else { return [] }
            return bar.moves.map { move in
                self.action(move.label) { $0.actions.moveBar(bar.kind, bar.id, move) }
            }
        }
        return part
    }

    /// "Tap to add text" on an empty track: its tools.
    private func hintPart(_ ghost: TimelineGeometry.Ghost, key: String) -> TimelineAccessibilityElement {
        let part = part(key)
        part.accessibilityLabel = ghost.label
        part.accessibilityTraits = .button
        part.accessibilityIdentifier = "edit.timeline.hint.\(ghost.lane.lane.rawValue)"
        let lane = ghost.lane
        part.frameInTimeline = { [weak self] in
            guard let self else { return .zero }
            let shown = self.shownFrame(ofContent: CGRect(x: 0, y: lane.y, width: 1, height: lane.height))
            let strip = CGRect(
                x: TimelineGeometry.stripLeading, y: shown.minY,
                width: max(0, self.bounds.width - TimelineGeometry.stripLeading - TimelineGeometry.stripTrailing), height: lane.height
            )
            return self.withReach(strip.intersection(self.tracksArea(fromX: 0)), inside: self.trackBand(ofContent: strip))
        }
        part.onActivate = { [weak self] in
            self?.actions.tap(ghost.target)
            return self != nil
        }
        return part
    }

    private func action(_ name: String, _ perform: @escaping (TimelineScrollingView) -> Void) -> UIAccessibilityCustomAction {
        UIAccessibilityCustomAction(name: name) { [weak self] _ in
            guard let self else { return false }
            perform(self)
            return true
        }
    }

    // MARK: - Where they are

    /// Where the tracks show, under the ruler: from `x` across, to the bottom.
    private func tracksArea(fromX x: CGFloat) -> CGRect {
        let top = geometry?.tracksTop ?? 0
        return CGRect(x: x, y: top, width: max(0, bounds.width - x), height: max(0, bounds.height - top))
    }

    /// A bar's frame as it is shown, cut to the tracks' strip right of the gutter; a bar scrolled away (in time, or under the ruler) keeps a
    /// sliver at the strip's edge on its side, so VoiceOver's outline stays on the timeline while the bar is read and picked.
    private func reachableFrame(ofContent rect: CGRect) -> CGRect {
        let area = tracksArea(fromX: TimelineGeometry.gutterWidth)
        guard area.width > 0, area.height > 0 else { return .zero }
        let shown = shownFrame(ofContent: rect)
        let visible = shown.intersection(area)
        if !visible.isNull, visible.width >= 1, visible.height >= 1 { return visible }
        let sliver = min(Self.offScreenSliver, area.width)
        let x = shown.maxX <= area.minX ? area.minX : max(area.minX, area.maxX - sliver)
        let y = min(max(shown.minY, area.minY), max(area.minY, area.maxY - min(shown.height, area.height)))
        return CGRect(x: x, y: y, width: sliver, height: min(max(1, shown.height), area.height))
    }

    /// `frame` grown about its middle to the least a finger (or VoiceOver's touch) reaches, `Metrics.hitTarget` each way, and kept inside
    /// the timeline: a short caption line or a 28 pt track is still found by touch, and its middle, where a tap picks it, doesn't move.
    ///
    /// `band`: the track it is on (`trackBand`), which it never reaches past: at the accessibility sizes the tracks are about 27 pt tall,
    /// and grown to 44 pt the music's reach covered the voice-over's top (13 pt), so a touch there could pick the wrong one.
    ///
    /// Only at the accessibility text sizes with the tracks out, where they are that tall: with a panel open the tracks are thin
    /// strips (about 11 pt between neighbours), and at the other sizes held to its band a bar's reach fell under the 44 pt a finger
    /// needs (the accessibility audit's hit area); there it keeps the whole 44 pt, as before.
    private func withReach(_ frame: CGRect, inside band: CGRect? = nil) -> CGRect {
        let grown = withReach(frame)
        guard let band, keepsReachOnItsTrack, !grown.isEmpty, grown.minY < band.minY || grown.maxY > band.maxY else { return grown }
        let top = max(grown.minY, min(band.minY, frame.minY)), bottom = min(grown.maxY, max(band.maxY, frame.maxY))
        return CGRect(x: grown.minX, y: top, width: grown.width, height: max(0, bottom - top))
    }

    /// A bar's reach stops halfway to the next track: the accessibility text sizes, every track at its own height (no panel open).
    private var keepsReachOnItsTrack: Bool {
        traitCollection.preferredContentSizeCategory.isAccessibilityCategory && geometry?.isCompact != true
    }

    /// The track `rect` (in the content) is on, as it is shown, out to halfway to the tracks above and below it. Nil off every track.
    private func trackBand(ofContent rect: CGRect) -> CGRect? {
        guard let lanes = geometry?.lanes.sorted(by: { $0.y < $1.y }),
              let index = lanes.firstIndex(where: { rect.midY >= $0.y && rect.midY <= $0.y + $0.height }) else { return nil }
        let lane = lanes[index]
        let top = index > 0 ? (lanes[index - 1].y + lanes[index - 1].height + lane.y) / 2 : lane.y
        let bottom = index + 1 < lanes.count ? (lane.y + lane.height + lanes[index + 1].y) / 2 : lane.y + lane.height
        return shownFrame(ofContent: CGRect(x: rect.minX, y: top, width: max(1, rect.width), height: bottom - top))
    }

    private func withReach(_ frame: CGRect) -> CGRect {
        guard !frame.isEmpty else { return frame }
        let reach = Metrics.hitTarget
        var grown = frame.insetBy(dx: -max(0, reach - frame.width) / 2, dy: -max(0, reach - frame.height) / 2)
        if grown.minX < bounds.minX { grown.origin.x = bounds.minX }
        if grown.maxX > bounds.maxX { grown.origin.x = max(bounds.minX, bounds.maxX - grown.width) }
        if grown.minY < bounds.minY { grown.origin.y = bounds.minY }
        if grown.maxY > bounds.maxY { grown.origin.y = max(bounds.minY, bounds.maxY - grown.height) }
        return grown
    }

    /// How much of the strip's edge a bar scrolled away keeps for VoiceOver's outline.
    private static let offScreenSliver: CGFloat = 12
}
