//
//  TimelineClipMenu.swift
//  Cue Studio
//

import UIKit

/// A right-click on a timeline clip (a Mac's mouse, where Cue runs as an iPad app; an iPad's pointer): the clip is picked, as a
/// click would pick it, and a menu offers Split, Duplicate and Delete, the clip bar's own actions (`QuickEditViewModel.perform`).
/// A secondary click (`buttonMaskRequired`) and the edit menu rather than a context menu, whose hold would take the 0.45 s hold that
/// opens Reorder. A finger never makes a secondary click, so the iPhone and the iPad by touch don't change.
@MainActor
final class TimelineClipMenu: NSObject, UIEditMenuInteractionDelegate {
    /// The clip under the click (a point in the view the menu is on), picked; nil where there is none (a handle, the ruler).
    private let pickClip: (CGPoint) -> UUID?
    private let perform: (UUID, EditorAction) -> Void
    private lazy var interaction = UIEditMenuInteraction(delegate: self)
    /// The clip the menu is open for.
    private var clipID: UUID?

    init(on view: UIView, pickClip: @escaping (CGPoint) -> UUID?, perform: @escaping (UUID, EditorAction) -> Void) {
        self.pickClip = pickClip
        self.perform = perform
        super.init()
        let click = UITapGestureRecognizer(target: self, action: #selector(clicked(_:)))
        click.buttonMaskRequired = .secondary
        view.addGestureRecognizer(click)
        view.addInteraction(interaction)
    }

    @objc private func clicked(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: recognizer.view)
        guard let id = pickClip(point) else { return }
        clipID = id
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
    }

    /// The menu for `id`: the clip bar's Split and Duplicate, with their names and symbols, then Delete.
    func menu(for id: UUID) -> UIMenu {
        let tools: [UIMenuElement] = [EditorToolbarTool.split, .duplicate].map { tool in
            UIAction(title: tool.label, image: UIImage(systemName: tool.systemImage)) { [weak self] _ in self?.perform(id, tool.action) }
        }
        let delete = UIAction(title: String(localized: "Delete"), image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.perform(id, .deleteClip)
        }
        return UIMenu(children: tools + [delete])
    }

    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        clipID.map(menu(for:))
    }
}
