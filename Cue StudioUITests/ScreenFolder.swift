//
//  ScreenFolder.swift
//  Cue StudioUITests
//

import XCTest

/// Pictures for the owner and for `tools/contrast/audit.py`, written only when the run names a folder for them
/// (`TEST_RUNNER_CUE_SCREENSHOT_DIR=<folder>`, `TEST_RUNNER_CUE_FIDELITY_DIR=<folder>`…; `TEST_RUNNER_` reaches the tests without it).
@MainActor
enum ScreenFolder {
    /// The folder the run names under `key`, made if it isn't there yet; nil when the run names none.
    static func folder(_ key: String) throws -> URL? {
        guard let path = ProcessInfo.processInfo.environment[key] else { return nil }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// `name`.png in the folder of `key` (and `name`.txt, the accessibility hierarchy, with `hierarchy`), after `settle` seconds for the
    /// screen to stand still; nothing when the run names no folder.
    static func save(
        _ app: XCUIApplication, _ name: String, in key: String = "CUE_SCREENSHOT_DIR", settle: UInt32 = 1, hierarchy: Bool = false
    ) throws {
        guard let folder = try folder(key) else { return }
        if settle > 0 { sleep(settle) }
        try app.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
        if hierarchy {
            try app.debugDescription.write(to: folder.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        }
    }
}
