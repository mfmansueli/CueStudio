//
//  ProUntilHeaderTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The Profile's plan card when Pro won't renew, on the narrowest iPhone: in every language the date is whole, beside the name or under it.
@MainActor
@Suite("ProUntilHeader")
struct ProUntilHeaderTests {
    /// The card's inside on an iPhone SE (375 pt, less the screen's and the card's margins).
    static let width: CGFloat = 375 - 2 * Metrics.gutter - 30
    /// 24 December 2027, read in 2026: the year is written.
    static let date = Date(timeIntervalSince1970: 1_829_649_600)

    static func header(_ localization: String) throws -> some View {
        let path = try #require(Bundle.main.path(forResource: localization, ofType: "lproj"))
        let format = try #require(Bundle(path: path)).localizedString(forKey: "Until %@", value: nil, table: nil)
        let locale = Locale(identifier: localization)
        let day = ProEnding.day(date, now: Date(timeIntervalSince1970: 1_797_000_000), locale: locale)
        return ProUntilHeader(until: String(format: format, day))
            .environment(\.locale, locale)
            .environment(\.layoutDirection, localization == "ar" ? .rightToLeft : .leftToRight)
    }

    @Test(arguments: Bundle.main.localizations.filter { $0 != "Base" }, [DynamicTypeSize.large, .xxxLarge, .accessibility3])
    func theDateIsWholeInEveryLanguage(localization: String, size: DynamicTypeSize) throws {
        let controller = UIHostingController(rootView: try Self.header(localization).dynamicTypeSize(size))
        let fitted = controller.sizeThatFits(in: CGSize(width: Self.width, height: .infinity))
        #expect(fitted.width <= Self.width + 0.5, "nothing is wider than the card")
        let image = try #require(ImageRenderer(
            content: try Self.header(localization).dynamicTypeSize(size).padding(12).frame(width: Self.width + 24).background(Color.black)
        ).uiImage)
        if let folder = ProcessInfo.processInfo.environment["CUE_PRO_UNTIL_DIR"] {
            try image.pngData()?.write(to: URL(fileURLWithPath: folder).appending(path: "\(localization)-\(size).png"))
        }
    }
}
