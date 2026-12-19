//
//  BeforeYouEditViewModel.swift
//  Cue Studio
//

import Foundation

/// Before you edit (owner, 17/12/2026): the first time a video recorded in parts is put together, its parts in the script's order, the
/// take of each (another one picked in place), a part left out with a tick, and Cut long pauses. Everything starts chosen: Edit video is
/// one tap. Nothing is claimed that wasn't heard: no count of pauses, and the switch greyed only where a take was already heard as too noisy.
@MainActor
@Observable
final class BeforeYouEditViewModel: Identifiable {
    let id = UUID()
    let rows: [PartsSheetRow]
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

    private let video: UUID?
    private let script: Script?
    private let takes: TakeLibraryService
    private var preferences: EditorPreferencesStoring

    /// - Parameters:
    ///   - script: the video's script as it is now; nil reads what its takes read.
    ///   - takes: where a take picked for its part becomes that part's star (so nothing asks again).
    init(parts: TakeParts, script: Script?, takes: TakeLibraryService, preferences: EditorPreferencesStoring) {
        let rows = PartsSheetPlan.rows(of: parts, script: script)
        self.rows = rows
        video = parts.video
        self.script = script
        self.takes = takes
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
        let row: PartsSheetRow
        var index: Int

        /// The part: going on to its next take keeps the same screen up.
        var id: String { row.id }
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
