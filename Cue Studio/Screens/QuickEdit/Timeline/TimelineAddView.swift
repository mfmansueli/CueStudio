//
//  TimelineAddView.swift
//  Cue Studio
//

import UIKit

/// The timeline's "+": a white square over the clips' frames, at the end of the video track, always in reach (owner, 16/12/2026, as in Instagram's Edits).
/// It stays near the right edge while the video goes on past it and rests after the last clip once that comes into sight
/// (`TimelineGeometry.addFrame(atOffsetX:viewportWidth:)`). A tap opens the system's menu from it: Camera, Photos, Files, Your takes
/// (`TimelineAddSource`). This view is the room under the ruler it shows in, moved up and down with the tracks like the gutter; touches
/// go through it, so a drag that starts on the square still scrubs (`TimelineScrollingView` answers its tap).
@MainActor
final class TimelineAddView: UIView {
    private let square = UIButton(type: .custom)

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        square.backgroundColor = .white
        square.tintColor = .black
        square.setImage(UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)), for: .normal)
        square.layer.cornerRadius = 7
        // Over a bright clip the white square still stands out.
        square.layer.shadowColor = UIColor.black.cgColor
        square.layer.shadowOpacity = 0.45
        square.layer.shadowRadius = 4
        square.layer.shadowOffset = CGSize(width: 0, height: 1)
        square.showsMenuAsPrimaryAction = true
        // `TimelineScrollingView+Accessibility` has its element, where a finger reaches it.
        square.isAccessibilityElement = false
        addSubview(square)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        false
    }

    /// Where the square is: across as on the timeline, down as in its content (nil: there is no video track to add to).
    var place: CGRect? {
        didSet {
            guard place != oldValue else { return }
            square.isHidden = place == nil
            guard let place else { return }
            // Not `frame`: a press scales the square about its middle.
            square.bounds = CGRect(origin: .zero, size: place.size)
            square.center = CGPoint(x: place.midX, y: place.midY)
            square.layer.shadowPath = UIBezierPath(roundedRect: square.bounds, cornerRadius: square.layer.cornerRadius).cgPath
        }
    }

    /// The system's menu, from the square, with what can be added now.
    func openMenu(_ sources: [TimelineAddSource], onPick: @escaping (TimelineAddSource) -> Void) {
        guard !sources.isEmpty else { return }
        square.menu = UIMenu(children: sources.map { source in
            let action = UIAction(title: source.label, image: UIImage(systemName: source.symbol)) { _ in onPick(source) }
            action.accessibilityIdentifier = "edit.timeline.add.\(source.rawValue)"
            return action
        })
        square.performPrimaryAction()
    }

    /// Moved across because a clip went away: it slides there with the clips (`TimelineMotion`).
    func slide(from x: CGFloat) {
        guard let place, abs(x - place.minX) > 0.5 else { return }
        TimelineMotion.shift(square.layer, by: x - place.minX)
    }

    /// Out of the way while a finger holds a handle: the clip's end is often right under it.
    var isAside = false {
        didSet {
            guard isAside != oldValue else { return }
            UIView.animate(withDuration: 0.15, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.square.alpha = self.isAside ? 0 : 1
            }
        }
    }

    /// A finger on it: it sinks until the finger lifts.
    func press(_ isDown: Bool) {
        let target: CGAffineTransform = isDown && !UIAccessibility.isReduceMotionEnabled ? CGAffineTransform(scaleX: 0.9, y: 0.9) : .identity
        guard square.transform != target else { return }
        UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.square.transform = target }
    }
}
