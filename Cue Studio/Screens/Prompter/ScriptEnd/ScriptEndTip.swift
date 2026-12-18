//
//  ScriptEndTip.swift
//  Cue Studio
//

import SwiftUI
import TipKit

/// After the first take Cue ever stopped at the script's end, its review says so once, and where to change it (owner, 18/12/2026): a tap
/// opens Camera settings at "Stop when script ends". TipKit keeps that it shows once.
struct ScriptEndTip: Tip {
    /// Set when "Stop when script ends" stops a take (`PrompterViewModel+ScriptEnd`).
    @Parameter static var stoppedAtTheEnd: Bool = false

    var id: String { "scriptEnd" }

    var title: Text { Text("Cue stops when your script ends") }

    var message: Text? { Text("Change it in Camera settings") }

    var rules: [Rule] {
        [#Rule(Self.$stoppedAtTheEnd) { $0 }]
    }

    var options: [any TipOption] {
        [Tips.MaxDisplayCount(1), Tips.IgnoresDisplayFrequency(true)]
    }
}
