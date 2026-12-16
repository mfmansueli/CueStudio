//
//  ClipInsertToastFitTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// The toast after a clip goes in before the music, beside its Move music along button, in every language the app has, on the
/// narrowest iPhone (SE, 375 pt) at the default text size: its words fit the two lines a toast with a button gets (`ToastView`),
/// so none is cut. On an iPhone 15 Pro (15/12/2026) it read "Video added as clip 1, at 00:00.0 · the vide…", and the reason for
/// the button never showed.
@MainActor
@Suite("Clip insert toast fit")
struct ClipInsertToastFitTests {
    /// The editor's toast: the SE's width less its margins (`EditorToastHost`).
    private static let toastWidth: CGFloat = 375 - 2 * 16
    /// What the pill gives to everything but the words and the button's title (`ToastView`): its padding (9 and 6), the space
    /// between the words and the button (10), the icon (`ToastIcon`, 26) and its space (10), the button's padding (14 a side).
    private static let besideTheWords: CGFloat = 9 + 6 + 10 + 26 + 10 + 2 * 14

    private func size(_ text: String, width: CGFloat, at type: DynamicTypeSize = .large) -> CGSize {
        let view = Text(text)
            .cueFont(.subheadline, weight: .semibold)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.typeFollowsScreenWidth, false)
            .environment(\.dynamicTypeSize, type)
        return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .infinity))
    }

    /// At the default text size. (At the larger ones before the accessibility sizes, the button alone takes most of an SE's
    /// pill in most languages, for every toast with a button: that is `ToastView`'s, not this toast's.)
    @Test(arguments: [DynamicTypeSize.large])
    func theWordsBesideMoveMusicAlongFitTwoLinesInEveryLanguage(at type: DynamicTypeSize) throws {
        let languages = Bundle.main.localizations.filter { $0 != "Base" }
        #expect(languages.count >= 20)
        let twoLines = size("A\nA", width: 1000, at: type).height
        // The icon grows with the text (`ToastIcon`: 26 pt at the default size, on the subheadline's curve).
        let icon = UIFontMetrics(forTextStyle: .subheadline)
            .scaledValue(for: 26, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type)))
        var cut: [String] = []
        for language in languages {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let button = String(localized: "Move music along", bundle: bundle)
            var message = ClipsViewModel.musicStaysMessage(clip: 12)
            message.locale = Locale(identifier: language)
            let words = String(localized: message)
            #expect(language.hasPrefix("en") || words != "Clip 12 added", "\(language) reads the English")
            let room = Self.toastWidth - Self.besideTheWords + 26 - icon - size(button, width: .infinity, at: type).width
            if size(words, width: room, at: type).height > twoLines + 0.5 { cut.append("\(language): “\(words)” in \(Int(room)) pt") }
        }
        #expect(cut.isEmpty, "Cut beside Move music along: \(cut)")
    }
}
