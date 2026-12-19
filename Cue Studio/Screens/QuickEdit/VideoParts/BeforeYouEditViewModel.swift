//
//  BeforeYouEditViewModel.swift
//  Cue Studio
//

import Foundation

/// Before you edit (owner, 17/12/2026): the first time a video recorded in parts is put together, its parts in the script's order, the
/// take of each (another one picked in place, a bad one thrown away from its preview), a part left out with a tick, and Cut long pauses.
/// Everything starts chosen: Edit video is one tap. Nothing is claimed that wasn't heard: no count of pauses, and the switch greyed only where
/// a take was already heard as too noisy.
@MainActor
@Observable
final class BeforeYouEditViewModel: Identifiable {
    let id = UUID()
    private(set) var rows: [PartsSheetRow]
    /// The rows that go in.
    private(set) var included: Set<String>
    /// The take each row plays, by row.
    private(set) var chosen: [String: UUID]
    /// The row whose takes are open.
    var expanded: String?
    /// A take of a part watched full screen (its ▶︎); nil when none is.
    var preview: Preview?
    /// Cut long pauses; remembered as the creator leaves it.
    var cutsLongPauses: Bool {
        didSet { preferences.cutsLongPauses = cutsLongPauses }
    }
    /// A take of the video was already heard in a room too noisy to tell pauses apart: the switch is off and says why.
    let pausesUnreliable: Bool
    /// A take thrown away from its preview, and the take of the same video to go on with: the review under the sheet may be showing the first.
    @ObservationIgnored var onDeleted: (_ deleted: Take, _ next: Take) -> Void = { _, _ in }
    /// Undo put that take back.
    @ObservationIgnored var onRestored: (Take) -> Void = { _ in }

    private let video: UUID?
    private let script: Script?
    private let takes: TakeLibraryService
    private let drafts: QuickEditDraftStoring
    private let toast: ToastService
    private var preferences: EditorPreferencesStoring
    /// The take thrown away that was its part's, and the one that plays since: Undo makes it the part's again, unless the creator picked one
    /// for that part meanwhile.
    @ObservationIgnored private var replaced: (take: UUID, by: UUID)?

    /// - Parameters:
    ///   - script: the video's script as it is now; nil reads what its takes read.
    ///   - takes: where a take picked for its part becomes that part's star (so nothing asks again).
    ///   - drafts: the edits left open: a take with one is never thrown away here.
    init(
        parts: TakeParts, script: Script?, takes: TakeLibraryService, drafts: QuickEditDraftStoring, toast: ToastService,
        preferences: EditorPreferencesStoring
    ) {
        let rows = PartsSheetPlan.rows(of: parts, script: script)
        self.rows = rows
        video = parts.video
        self.script = script
        self.takes = takes
        self.drafts = drafts
        self.toast = toast
        self.preferences = preferences
        let leftOut = parts.video.map(preferences.partsLeftOut(inVideo:)) ?? []
        included = Set(rows.filter { row in
            row.isRecorded && row.startsIncluded && !row.takes.contains { leftOut.contains($0.id) }
        }.map(\.id))
        chosen = Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.takes.first.map { (row.id, $0.id) } })
        pausesUnreliable = rows.flatMap(\.takes).contains { take in
            take.edit?.pauseHearings.contains { $0.sourceID == nil && $0.hearing == .tooMuchBackgroundSound } == true
        }
        cutsLongPauses = pausesUnreliable ? false : preferences.cutsLongPauses
    }

    // MARK: - Reading

    var count: Int { included.count }

    /// The video's length as chosen: each ticked part's take, whole, or its piece's share of it.
    var length: TimeInterval {
        rows.filter { included.contains($0.id) }.reduce(0) { total, row in total + (chosenTake(row).map { length(of: $0, in: row) } ?? 0) }
    }

    /// How long `take` plays as `row`: its piece's share when it is the take that plays in pieces (another try plays whole).
    func length(of take: Take, in row: PartsSheetRow) -> TimeInterval {
        take.id == row.takes.first?.id ? row.seconds ?? take.duration : take.duration
    }

    /// "Take 4 · 0:31", with how long it plays as `row`.
    func takeLine(_ take: Take, in row: PartsSheetRow) -> String {
        PartsWords.take(take, length: length(of: take, in: row))
    }

    var summary: String {
        count == 0 ? PartsWords.nothingSelected : PartsWords.summary(count, length: length)
    }

    var editTitle: String { PartsWords.editVideo(count) }
    var canEdit: Bool { count > 0 }

    func isIncluded(_ row: PartsSheetRow) -> Bool { included.contains(row.id) }

    func chosenTake(_ row: PartsSheetRow) -> Take? {
        row.takes.first { $0.id == chosen[row.id] } ?? row.takes.first
    }

    /// What a take's row says after its number and length: "In your video" on the one chosen, the reason the first one stands (when
    /// there is a true one), "Newest" on the newest of several when no reason says it already.
    func notes(for take: Take, in row: PartsSheetRow) -> [String] {
        var notes: [String] = []
        if take.id == chosenTake(row)?.id, isIncluded(row) { notes.append(PartsWords.inYourVideo) }
        if take.id == row.takes.first?.id, let reason = row.reason { notes.append(PartsWords.reason(reason)) }
        if row.takes.count > 1, take.id == row.newest?.id, !(take.id == row.takes.first?.id && row.reason == .newest) {
            notes.append(PartsWords.reason(.newest))
        }
        if row.stoppedMidSentence.contains(take.id) { notes.append(PartsWords.stoppedMidSentence) }
        return notes
    }

    // MARK: - Choosing

    func toggle(_ row: PartsSheetRow) {
        guard row.isRecorded else { return }
        if included.contains(row.id) { included.remove(row.id) } else { included.insert(row.id) }
        Haptics.selection()
        rememberLeftOut()
    }

    /// Opens or closes a part's takes.
    func toggleTakes(_ row: PartsSheetRow) {
        guard row.takes.count > 1 else { return }
        expanded = expanded == row.id ? nil : row.id
    }

    /// Another take for the part: it plays, the part goes in, and it becomes the part's pick.
    func choose(_ take: Take, in row: PartsSheetRow) {
        guard row.takes.contains(where: { $0.id == take.id }) else { return }
        Haptics.selection()
        if replaced.map({ replaced in row.takes.contains { $0.id == replaced.by } }) == true { replaced = nil }
        chosen[row.id] = take.id
        if !included.contains(row.id) {
            included.insert(row.id)
            rememberLeftOut()
        }
        // Only the other takes of this part lose their star (`TakeLibraryService.setBest`).
        takes.setBest(take.id, isBest: true, script: script)
    }

    // MARK: - Watching a take

    /// A part's take watched full screen: the row and which of its takes (`row.takes`, in the list's order).
    struct Preview: Identifiable, Equatable {
        /// This showing: going on to the part's next take, or a take thrown away, keeps the same screen up.
        let id = UUID()
        var row: PartsSheetRow
        var index: Int

        var take: Take { row.takes[index] }
        /// Other takes of the part to go to: Next and the swipe.
        var hasOthers: Bool { row.takes.count > 1 }
    }

    /// ▶︎ on a take of a part: it plays full screen.
    func watch(_ take: Take, in row: PartsSheetRow) {
        guard let index = row.takes.firstIndex(where: { $0.id == take.id }) else { return }
        preview = Preview(row: row, index: index)
    }

    /// Goes on to the part's next take in the list's order (`offset` 1), or back to the one before it (-1). After the last comes the first
    /// again: the creator goes back and forth between two takes to compare them (owner, 19/12/2026).
    func watchNeighbor(_ offset: Int) {
        guard var shown = preview, shown.hasOthers else { return }
        let count = shown.row.takes.count
        shown.index = (shown.index + offset % count + count) % count
        preview = shown
        Haptics.selection()
    }

    /// Use this in the preview: the take plays for its part, as a tap on it in the list does, and the list comes back.
    func useWatched() {
        guard let shown = preview else { return }
        choose(shown.take, in: shown.row)
        preview = nil
    }

    /// Whether the preview offers its trash: only for a take the part can do without and nothing else needs. Never the part's only take, one
    /// that is in another part too (it plays in pieces, or says another part whole), or one that holds work (an edit kept or open, a video
    /// already saved or shared: `OtherTakes.holdsWork`).
    func canDelete(_ shown: Preview) -> Bool {
        let take = shown.take
        return shown.hasOthers && !shown.row.saysAnotherPart.contains(take.id) && rows.count(where: { $0.takes.contains { $0.id == take.id } }) == 1
            && !OtherTakes.holdsWork(take) { drafts.hasDraft(for: $0) }
    }

    /// The trash in the preview: the take goes at once, with the review's Undo, and the part's next take comes on screen; with one left there
    /// is nothing more to compare, and the list comes back. A part whose take it was plays the one the parts' rule gives (`TakeParts`).
    func deleteWatched() {
        guard let shown = preview, canDelete(shown) else { return }
        let take = shown.take, next = shown.row.takes[(shown.index + 1) % shown.row.takes.count]
        let wasChosen = chosenTake(shown.row)?.id == take.id
        // Undo can still be tapped once the sheet is gone: the review under it goes back to the take too.
        TakeDeletion(takes: takes, toast: toast).delete([take.id], saying: { _ in PartsWords.takeDeleted }, onUndo: { self.putBack(take) })
        guard takes.take(id: take.id) == nil else { return }
        readAgain()
        replaced = wasChosen ? rows.first { $0.takes.contains { $0.id == next.id } }.flatMap(chosenTake).map { (take.id, $0.id) } : nil
        show(next)
        onDeleted(take, next)
    }

    /// Undo: the take is in its part again, the part's if it was, and back on screen when the preview is still up.
    private func putBack(_ take: Take) {
        readAgain()
        if let replaced, replaced.take == take.id, let row = rows.first(where: { $0.takes.contains { $0.id == take.id } }) {
            chosen[row.id] = take.id
        }
        replaced = nil
        if preview != nil { show(take) }
        onRestored(take)
    }

    /// The preview goes on with `take`, in its part as it is now; a part with one take left closes it.
    private func show(_ take: Take) {
        guard var shown = preview else { return }
        guard let row = rows.first(where: { $0.takes.contains { $0.id == take.id } }), row.takes.count > 1,
              let index = row.takes.firstIndex(where: { $0.id == take.id }) else {
            preview = nil
            return
        }
        (shown.row, shown.index) = (row, index)
        preview = shown
    }

    /// The parts again from the library, after a take was thrown away or came back: a part keeps its tick, its open list, and the take picked
    /// for it while it is there.
    private func readAgain() {
        guard let left = rows.lazy.flatMap(\.takes).compactMap({ self.takes.take(id: $0.id) }).first else { return }
        let before = (rows: rows, included: included, chosen: chosen, expanded: expanded)
        rows = PartsSheetPlan.rows(of: takes.parts(of: left, script: script), script: script)
        (included, chosen, expanded) = ([], [:], nil)
        for row in rows {
            let ids = Set(row.takes.map(\.id))
            let old = before.rows.first { $0.id == row.id } ?? before.rows.first { !ids.isDisjoint(with: $0.takes.map(\.id)) }
            if row.isRecorded, old.map({ before.included.contains($0.id) }) ?? row.startsIncluded { included.insert(row.id) }
            let pick = old.flatMap { before.chosen[$0.id] }
            chosen[row.id] = pick.map(ids.contains) == true ? pick : row.takes.first?.id
            if let old, old.id == before.expanded, row.takes.count > 1 { expanded = row.id }
        }
    }

    /// Where `take` plays as `row` in its recording: what goes in the video, and what its preview shows (`PartsSheetPlan.stretch`).
    func stretch(of take: Take, in row: PartsSheetRow) -> TimeSpan {
        PartsSheetPlan.stretch(of: take, in: row, among: rows)
    }

    func videoURL(for take: Take) -> URL {
        takes.videoURL(for: take)
    }

    /// "2 of 3 · In your video · Newest": where the preview's take is among the part's, and what its line in the list says.
    func previewDetails(_ shown: Preview) -> String {
        ([PartsWords.place(shown.index + 1, of: shown.row.takes.count)] + notes(for: shown.take, in: shown.row)).joined(separator: " · ")
    }

    /// What the editor opens with; nil with nothing ticked.
    var opening: PartsOpening? {
        PartsSheetPlan.opening(rows: rows, included: included, chosen: chosen, cutsLongPauses: cutsLongPauses && !pausesUnreliable)
    }

    /// The parts unticked that would otherwise go in, kept so the sheet comes back with them unticked (after Record ›).
    private func rememberLeftOut() {
        guard let video else { return }
        let leftOut = rows.filter { $0.isRecorded && $0.startsIncluded && !included.contains($0.id) }.flatMap(\.takes).map(\.id)
        preferences.setPartsLeftOut(Set(leftOut), inVideo: video)
    }
}
