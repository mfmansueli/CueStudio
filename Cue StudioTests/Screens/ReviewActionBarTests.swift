//
//  ReviewActionBarTests.swift
//  Cue StudioTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The review's buttons at the accessibility sizes, two to a row: each name reads whole on its own words (`WholeWordsLabel`: one line,
/// else two between words, else each line a little smaller, down to 3/4), never split inside a word nor cut, in every language Cue speaks.
@MainActor
@Suite("ReviewActionBar")
struct ReviewActionBarTests {
    /// The narrowest button: two to a row on a 375 pt iPhone (SE), inside the review's 16 pt margins with 8 pt between them.
    private static let narrowest: CGFloat = (375 - 2 * 16 - 8) / 2
    /// The SE's share of the boards' type (`ScreenProportion`).
    private static let seProportion: CGFloat = 0.96
    /// Every name a button of the review can have (`ReviewActionBar`, `ReviewControls`).
    private static let names = ["Edit", "Continue", "Retake", "Save", "Saved", "Script", "Next part"]

    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5])
    func everyNameReadsWholeInTheNarrowestButton(size: DynamicTypeSize) throws {
        let font = UIFont.systemFont(ofSize: InterfaceType.size(12.5, for: size, proportion: Self.seProportion), weight: .semibold)
        var checked = 0
        for localization in Bundle.main.localizations where localization != "Base" {
            let bundle = try #require(Bundle.main.path(forResource: localization, ofType: "lproj").flatMap(Bundle.init(path:)))
            for key in Self.names {
                let name = bundle.localizedString(forKey: key, value: nil, table: nil)
                let lines = (LabelLineBreak.twoLines(name) ?? name).components(separatedBy: "\n")
                let widest = lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
                #expect(widest * 0.75 <= Self.narrowest, "\(localization) «\(name)» at \(size): \(widest) pt")
                checked += 1
            }
        }
        #expect(checked >= 24 * Self.names.count)
    }
}
