//
//  XCUIApplication+TakeReview.swift
//  Cue StudioUITests
//

import XCTest

extension XCUIApplication {
    /// After Stop, the new take's review: a take that read to the script's end (or one with no script) opens it; a part stopped inside the
    /// script keeps the camera with the line that says it is in (DESIGN_PROJECT, "Partes na câmera"), its review one tap away: the line's
    /// Watch during the first voyage, Last take after it.
    func openReviewOfTheNewTake(timeout: TimeInterval = 20) {
        let back = buttons["review.backButton"]
        let card = staticTexts["prompter.continuation"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if back.exists { return }
            if card.exists {
                let watch = buttons["prompter.continuation.watch"]
                if watch.exists {
                    watch.tap()
                    return
                }
                let lastTake = buttons["prompter.lastTakeButton"]
                if !lastTake.isHittable { descendants(matching: .any)["prompter.showControlsArea"].firstMatch.tap() }
                _ = lastTake.waitForHittable(timeout: 5)
                lastTake.tap()
                return
            }
            _ = back.waitForExistence(timeout: 1)
        }
    }
}
