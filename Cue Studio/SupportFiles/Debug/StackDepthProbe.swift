//
//  StackDepthProbe.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// How deep the main thread's stack is where the review works out a video's parts (`TakeReviewViewModel.partsState`), for the test that
/// keeps the review of a part well inside the iPhone's stack (`TakeReviewStackTests`). On 18/12/2026, built inside the review's body, it ran
/// the main thread out of stack on the iPhone 15 Pro (the review of a part after Redo this part; `SeparateBody`).
@MainActor
enum StackDepthProbe {
    /// The deepest point noted since `reset()`, in bytes from the top of the thread's stack.
    private(set) static var deepest = 0

    static func reset() {
        deepest = 0
    }

    static func note() {
        let top = Int(bitPattern: pthread_get_stackaddr_np(pthread_self()))
        var marker: UInt8 = 0
        let here = withUnsafeMutablePointer(to: &marker) { Int(bitPattern: $0) }
        deepest = max(deepest, top - here)
    }
}
#endif
