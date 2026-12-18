//
//  DockWaveHost.swift
//  Cue Studio
//

import SwiftUI

/// Tells the dock's wave (`DockWaveService`) when Scripts is arrived at and when the creator is busy, and sends it once Scripts has been
/// still long enough (`DockWaveSchedule`). An arrival: the dock appearing, coming out from under a sheet, a cover, a page or another tab, and
/// Cue back from the background. Busy: the dock's own (`isBusy`: typing, dictating, an idea flying, its first row folded), the list
/// scrolling, the search field at the top of the list with the keyboard, a toast, a tip floating over the dock, Cue not active, VoiceOver and Reduce Motion.
struct DockWaveHost: ViewModifier {
    /// Something has Scripts' place: a sheet, a cover, a page, another tab.
    let isCovered: Bool
    let isBusy: Bool

    @Environment(DockWaveService.self) private var wave
    @Environment(ToastService.self) private var toast
    @Environment(GuidanceGate.self) private var guidance
    @Environment(\.isScriptsListScrolling) private var isScrolling
    @Environment(\.isScriptsSearchTyping) private var isSearching
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// Scripts isn't in front: coming back to it is an arrival.
    private var isAway: Bool { isCovered || scenePhase == .background }

    /// A tip of the first voyage or of My Cue Voice is floating over the dock: one thing at a time.
    private var hasTip: Bool {
        guidance.holders[.scripts].map { [.voyageTip, .voiceTip].contains($0) } ?? false
    }

    private var isQuiet: Bool {
        !isAway && !isBusy && !isScrolling && !isSearching && scenePhase == .active && toast.message == nil && !hasTip && !voiceOver && !reduceMotion
    }

    private struct Moment: Equatable {
        var arrivals: Int
        var isQuiet: Bool
    }

    func body(content: Content) -> some View {
        content
            .onAppear { wave.arrived() }
            .onChange(of: isAway) { _, away in if !away { wave.arrived() } }
            .onChange(of: isQuiet, initial: true) { _, quiet in wave.update(isBusy: !quiet) }
            .task(id: Moment(arrivals: wave.schedule.arrivals, isQuiet: isQuiet)) {
                guard let wait = wave.wait() else { return }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                wave.playIfDue()
            }
    }
}

extension EnvironmentValues {
    /// The Scripts list is scrolling (`ScriptsView`): the dock's wave waits for it to stop.
    @Entry var isScriptsListScrolling = false
    /// The search field at the top of the Scripts list has the keyboard (`ScriptsView`): the creator is typing, so the wave waits, as it
    /// does for the idea field (a wave under the keyboard would pass unseen).
    @Entry var isScriptsSearchTyping = false
}
