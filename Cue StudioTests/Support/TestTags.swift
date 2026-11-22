//
//  TestTags.swift
//  Cue StudioTests
//

import Testing

/// Tags that label the slow suites in Xcode's test navigator and reports. `scripts/test.sh fast` leaves them out by their containers'
/// names (`-skip-testing`: `RealExports`, `RealMedia`), since xcodebuild ignores the plan's `skippedTags` and `skippedTests` for them;
/// the Full plan runs everything.
extension Tag {
    /// The suites inside `RealExports`: real encoding, the slowest and least steady part of the unit run.
    @Tag static var realExports: Self
    /// The suites inside `RealMedia`: the editor on a real recording, with the real editing service and player, or footage encoded or
    /// tracked for real.
    @Tag static var realMedia: Self
}
