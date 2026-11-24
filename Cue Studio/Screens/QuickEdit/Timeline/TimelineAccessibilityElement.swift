//
//  TimelineAccessibilityElement.swift
//  Cue Studio
//

import UIKit

/// One thing of the timeline as VoiceOver, Switch Control and Voice Control see it (`TimelineScrollingView+Accessibility`): the playhead's
/// adjustable timeline, a bar, ▾ or an empty track's hint. The timeline draws them all in one view, so each is an element of its own whose frame
/// is asked of the timeline every time (it follows the content as it scrolls) and whose activation, adjustments and actions are the timeline's.
@MainActor
final class TimelineAccessibilityElement: UIAccessibilityElement {
    /// Where it is, in the timeline's own points.
    var frameInTimeline: () -> CGRect = { .zero }
    var onActivate: (() -> Bool)?
    var onIncrement: (() -> Void)?
    var onDecrement: (() -> Void)?
    /// Read when asked, so a value that changes all the time (the playhead's) is never stale.
    var currentValue: (() -> String?)?
    /// Made when asked: a bar's actions name what it can do now.
    var currentActions: (() -> [UIAccessibilityCustomAction])?

    override var accessibilityFrame: CGRect {
        get {
            guard let view = accessibilityContainer as? UIView else { return .zero }
            return UIAccessibility.convertToScreenCoordinates(frameInTimeline(), in: view)
        }
        set { _ = newValue }
    }

    override var accessibilityValue: String? {
        get { currentValue.map { $0() } ?? super.accessibilityValue }
        set { super.accessibilityValue = newValue }
    }

    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get { currentActions.map { $0() } ?? super.accessibilityCustomActions }
        set { super.accessibilityCustomActions = newValue }
    }

    override func accessibilityActivate() -> Bool {
        onActivate?() ?? false
    }

    override func accessibilityIncrement() {
        onIncrement?()
    }

    override func accessibilityDecrement() {
        onDecrement?()
    }
}
