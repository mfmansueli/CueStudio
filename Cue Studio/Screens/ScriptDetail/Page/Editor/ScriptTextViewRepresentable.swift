//
//  ScriptTextViewRepresentable.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// `ScriptTextView` in the page. The words, the selection and the keyboard go both ways: what the creator types, selects or undoes
/// goes up to the page; what the page changes (the AI, a tool, a cue from the bar) comes down. A change the editor reported is not
/// taken back for one from outside (`lastReported`), and nothing goes up while the page's own change is being applied (`isApplying`).
struct ScriptTextViewRepresentable: UIViewRepresentable {
    @Binding var text: String
    @Binding var selection: Range<Int>?
    let style: ScriptTextStyle
    let minimumHeight: CGFloat
    var focus: FocusState<ScriptPageFocus?>.Binding
    let undo: ScriptEditorUndo?
    let onEdit: () -> Void
    let onCaret: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ScriptTextView {
        let view = ScriptTextView(style: style)
        view.delegate = context.coordinator
        context.coordinator.watchOtherFields(for: view)
        view.show(text)
        context.coordinator.lastReported = text
        #if DEBUG
        if ScriptTypingProbe.isAsked { context.coordinator.probe = ScriptTypingProbe(view: view) }
        if ScriptTypingRobot.isAsked { context.coordinator.robot = ScriptTypingRobot(view: view) }
        #endif
        if let selection {
            view.select(characters: selection)
            context.coordinator.lastReportedSelection = selection
        }
        return view
    }

    func updateUIView(_ view: ScriptTextView, context: Context) {
        ScriptTypingTimeline.measure("Update") { update(view, context: context) }
    }

    private func update(_ view: ScriptTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.isApplying = true
        defer { coordinator.isApplying = false }
        view.style = style
        if text != coordinator.lastReported {
            // A step of the page's history (a tool's rewrite taken back or put back by ↶ / ↷) comes in whole, as when the keyboard is down.
            if view.isFirstResponder, undo?.takePageStep() != true {
                view.replace(with: text)
            } else {
                view.show(text)
            }
            coordinator.lastReported = text
            view.invalidateIntrinsicContentSize()
            undo?.refresh()
        }
        if selection != coordinator.lastReportedSelection {
            if let selection { view.select(characters: selection) }
            coordinator.lastReportedSelection = selection
        }
        followFocus(view, coordinator: coordinator)
    }

    static func dismantleUIView(_ view: ScriptTextView, coordinator: Coordinator) {
        coordinator.parent.undo?.detach(from: view.undoManager)
        coordinator.stopWatchingOtherFields()
        coordinator.keystrokes.stop()
        #if DEBUG
        coordinator.probe?.stop()
        coordinator.robot?.stop()
        #endif
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: ScriptTextView, context: Context) -> CGSize? {
        ScriptTypingTimeline.measure("Measure") { size(proposal, view: view) }
    }

    private func size(_ proposal: ProposedViewSize, view: ScriptTextView) -> CGSize? {
        let width = proposal.width ?? view.bounds.width
        guard width > 0, width.isFinite else { return nil }
        return CGSize(width: width, height: max(minimumHeight, view.fittingHeight(for: width)))
    }

    /// The page moves the keyboard with its focus (`.text` after the title or an alert, nil for Done): the text view follows when the
    /// page's focus changes, on the next turn of the run loop, so it never changes first responder in the middle of an update. Only on
    /// a change: an alert's field that takes the keyboard while the page still says `.text` keeps it.
    private func followFocus(_ view: ScriptTextView, coordinator: Coordinator) {
        let wantsKeyboard = focus.wrappedValue == .text
        let changed = wantsKeyboard != coordinator.pageWantedKeyboard
        coordinator.pageWantedKeyboard = wantsKeyboard
        guard changed, wantsKeyboard != view.isFirstResponder, view.window != nil else { return }
        let focus = focus
        DispatchQueue.main.async {
            if focus.wrappedValue == .text, !view.isFirstResponder {
                view.becomeFirstResponder()
            } else if focus.wrappedValue != .text, view.isFirstResponder {
                view.resignFirstResponder()
            }
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ScriptTextViewRepresentable
        var lastReported = ""
        var lastReportedSelection: Range<Int>?
        var isApplying = false
        /// Whether the page's focus last asked for the keyboard here.
        var pageWantedKeyboard = false
        /// How long each letter takes to reach the screen (Instruments, `PerformanceDeviceUITests`).
        let keystrokes = ScriptKeystrokeClock()
        #if DEBUG
        /// `-uiTestTypingProbe`: how fluid the typing was, in the words' accessibility label.
        var probe: ScriptTypingProbe?
        /// `-uiTestAutoType`: a sentence typed at a person's pace, for the probe.
        var robot: ScriptTypingRobot?
        #endif
        /// Where the creator's edit happened, so only its paragraphs are painted again.
        private var pendingEdit: NSRange?
        /// A field elsewhere that has the keyboard (the "New cue" alert's, the title), and what tells when one starts and ends.
        private weak var otherField: UITextField?
        private var fieldObservers: [NSObjectProtocol] = []

        init(parent: ScriptTextViewRepresentable) {
            self.parent = parent
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.undo?.attach(textView.undoManager)
            #if DEBUG
            probe?.start()
            robot?.start()
            #endif
            pageWantedKeyboard = true
            if parent.focus.wrappedValue != .text { parent.focus.wrappedValue = .text }
        }

        /// The keyboard left the words. When another field took it while the page still writes (the "New cue" alert), the page
        /// keeps its focus and the words take the keyboard back when that field is done: putting the page's focus to nil would make
        /// SwiftUI end editing everywhere, the alert's field too. Otherwise (Done, the keyboard swiped away) the page loses its focus.
        func textViewDidEndEditing(_ textView: UITextView) {
            // On the next turn: the field taking the keyboard only says so after this one has let it go.
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView, !textView.isFirstResponder else { return }
                if self.parent.focus.wrappedValue == .text, self.otherField != nil { return }
                self.pageWantedKeyboard = false
                if self.parent.focus.wrappedValue == .text { self.parent.focus.wrappedValue = nil }
            }
        }

        func watchOtherFields(for view: ScriptTextView) {
            let center = NotificationCenter.default
            fieldObservers = [
                center.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: .main) { [weak self] note in
                    let field = note.object as? UITextField
                    MainActor.assumeIsolated { self?.otherField = field }
                },
                center.addObserver(forName: UITextField.textDidEndEditingNotification, object: nil, queue: .main) { [weak self, weak view] note in
                    let field = note.object as? UITextField
                    MainActor.assumeIsolated { self?.otherFieldEnded(field, view: view) }
                },
            ]
        }

        func stopWatchingOtherFields() {
            fieldObservers.forEach(NotificationCenter.default.removeObserver)
            fieldObservers = []
        }

        /// The field that borrowed the keyboard is done: back to the words if the page still writes and nothing else took it.
        private func otherFieldEnded(_ field: UITextField?, view: ScriptTextView?) {
            guard field === otherField else { return }
            otherField = nil
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view, self.otherField == nil, !view.isFirstResponder, view.window != nil,
                      self.parent.focus.wrappedValue == .text else { return }
                if !view.becomeFirstResponder() {
                    self.pageWantedKeyboard = false
                    self.parent.focus.wrappedValue = nil
                }
            }
        }

        func textView(_ textView: UITextView, shouldChangeTextInRanges ranges: [NSValue], replacementText text: String) -> Bool {
            keystrokes.keyPressed()
            #if DEBUG
            probe?.keyPressed()
            #endif
            let ranges = ranges.map(\.rangeValue)
            if !isApplying { (textView as? ScriptTextView)?.willEdit(ranges, with: text) }
            if let first = ranges.first {
                let end = ranges.map(NSMaxRange).max() ?? NSMaxRange(first)
                pendingEdit = NSRange(location: first.location, length: end - first.location + (text as NSString).length)
            }
            // Deleting into a cue deletes all of it, as one step the creator can undo.
            guard !isApplying, ranges.count == 1, let view = textView as? ScriptTextView,
                  let whole = view.cueDeletion(replacing: ranges[0], with: text) else { return true }
            view.delete(whole)
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            ScriptTypingTimeline.measure("Edit") { didChange(textView) }
        }

        private func didChange(_ textView: UITextView) {
            guard let view = textView as? ScriptTextView else { return }
            let edited = pendingEdit
            pendingEdit = nil
            parent.undo?.refresh()
            // A change from the page paints itself (`ScriptTextView.replace(with:)`). Painting the words while a word is still being
            // composed (Japanese, Chinese…) would end the composition.
            guard !isApplying else { return }
            if view.markedTextRange == nil { view.restyleAfterEdit(around: edited) }
            // Native, once: the page compares and measures these words, which a string bridged from the text storage makes slow.
            var plain = view.textStorage.string
            plain.makeContiguousUTF8()
            if plain != lastReported {
                lastReported = plain
                parent.text = plain
                parent.onEdit()
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            ScriptTypingTimeline.measure("Selection") { didChangeSelection(textView) }
        }

        private func didChangeSelection(_ textView: UITextView) {
            guard let view = textView as? ScriptTextView, view.markedTextRange == nil else { return }
            // A word typed after a cue or inside the AI's passage is a plain word.
            view.typingAttributes = view.style.bodyAttributes
            guard !isApplying else { return }
            let utf16 = view.selectedRange
            if utf16.length == 0 { parent.onCaret(utf16.location) }
            // Only a selection goes up, in characters (the AI bar needs it): a caret moving as letters are typed would redraw the page on
            // every one, and counting the characters up to it would cost a pass through the words.
            let selected = utf16.length == 0 ? nil : view.characterSelection.flatMap { $0.isEmpty ? nil : $0 }
            lastReportedSelection = selected
            if parent.selection != selected { parent.selection = selected }
        }
    }
}
