//
//  TestBundle.swift
//  Cue StudioTests
//

import Foundation
import Testing

/// The test bundle's own files (`Fixtures/`, copied into the bundle), not the app's: the app is the test host's main bundle.
enum TestBundle {
    private final class Token {}

    static var bundle: Bundle { Bundle(for: Token.self) }

    /// The bundled file `name`.`fileExtension`. A missing one fails the test where it was asked for.
    static func url(_ name: String, _ fileExtension: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> URL {
        try #require(
            bundle.url(forResource: name, withExtension: fileExtension), "\(name).\(fileExtension) isn't in the test bundle",
            sourceLocation: sourceLocation
        )
    }
}
