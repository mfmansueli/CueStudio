//
//  BetterJoins.swift
//  Cue Studio
//

import Foundation

/// The off switch of the export's joins from the join lab (17/12/2026): the cut slid inside a pause (`PauseCutSlide`), the morph cut
/// (`MorphCutPlan`) and the room's sound under a cut between two recordings (`RoomTonePlan`). Off, every cut exports as in 1.0.2;
/// nothing they do is stored in an edit, so turning them off never changes one. In Debug, `-uiTestPlainJoins` turns them off.
nonisolated enum BetterJoins {
    static var isEnabled: Bool {
        #if DEBUG
        !CommandLine.arguments.contains("-uiTestPlainJoins")
        #else
        true
        #endif
    }
}
