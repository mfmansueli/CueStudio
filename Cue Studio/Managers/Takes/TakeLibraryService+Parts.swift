//
//  TakeLibraryService+Parts.swift
//  Cue Studio
//

import Foundation

extension TakeLibraryService {
    /// The takes of `take`'s video in order, one for each part (`TakeParts`). One part, `take` itself, for anything that isn't a script's
    /// video recorded in parts.
    /// - Parameter script: the take's script as it is now; nil when it is gone.
    func parts(of take: Take, script: Script?) -> TakeParts {
        TakeParts(of: take, among: takes, script: script)
    }

    /// The video a script's next take for `platform` joins (`TakeVideoKey.current`).
    func currentVideo(ofScript scriptID: UUID, platform: Platform?) -> TakeVideoKey {
        TakeVideoKey.current(ofScript: scriptID, platform: platform, in: takes)
    }
}
