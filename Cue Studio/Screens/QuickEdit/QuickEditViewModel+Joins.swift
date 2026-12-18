//
//  QuickEditViewModel+Joins.swift
//  Cue Studio
//

import Foundation

/// The export's cuts are decided while the creator edits, not when the video is written (`JoinPreparation`): where each pause cut
/// lands and which cuts morph, kept per cut (`JoinAnswers`), so Save and Share only draw. A change starts it again after
/// `joinsDelay`; a cut already decided isn't decided twice, and one that moved is another cut.
extension QuickEditViewModel {
    /// How long the edit must stay the same before its cuts are decided: a trim being dragged decides once, when it rests.
    static let joinsDelay = Duration.seconds(2)

    func prepareJoinsWhenSettled() {
        guard BetterJoins.isEnabled, source == .ready else { return }
        jobs.start(.joins) { [weak self] _ in
            try? await Task.sleep(for: Self.joinsDelay)
            guard !Task.isCancelled, let self, self.source == .ready else { return }
            await self.editing.prepareJoins(forVideoAt: self.videoURL, edit: self.edit)
        }
    }
}
