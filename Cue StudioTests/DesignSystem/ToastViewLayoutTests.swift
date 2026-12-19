//
//  ToastViewLayoutTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
import UIKit
@testable import Cue_Studio

/// A toast with a button never cuts its words at the larger text sizes: on an SE, beside "Move music along" in German, Spanish,
/// Italian, Dutch or Portuguese, the words had 21 to 90 pt at the largest size before the accessibility ones, so the button goes
/// under them there. At the default size and smaller, and wherever the words fit beside the button, the pill is the row it was. A
/// message alone takes the lines it needs at the accessibility sizes.
@MainActor
@Suite("ToastView layout")
struct ToastViewLayoutTests {
    /// The pill on an SE and on a Pro Max: the screen less the hosts' margins (16 a side).
    private static let widths: [CGFloat] = [375 - 32, 440 - 32]
    /// The button's row under the words (`Metrics.hitTarget`), and the pill's padding above and below them.
    private static let underTheWords: CGFloat = 44
    private static let padding: CGFloat = 12

    private func toast(_ message: String, _ button: String?, at type: DynamicTypeSize, mayGoUnder: Bool = false) -> some View {
        ToastView(message: message, action: button.map { ToastAction(title: $0, mayGoUnder: mayGoUnder) {} })
            .environment(\.typeFollowsScreenWidth, false)
            .environment(\.dynamicTypeSize, type)
            .environment(\._accessibilityReduceMotion, true)
    }

    private func height(of view: some View, width: CGFloat) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .infinity)).height
    }

    private func words(_ text: String, at type: DynamicTypeSize) -> some View {
        Text(text).cueFont(.subheadline, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            .environment(\.typeFollowsScreenWidth, false).environment(\.dynamicTypeSize, type)
    }

    /// The same toast in `language` ("Clip 12 added" · Move music along).
    private func texts(in language: String) throws -> (message: String, button: String) {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        var message = ClipsViewModel.musicStaysMessage(clip: 12)
        message.locale = Locale(identifier: language)
        return (String(localized: message), String(localized: "Move music along", bundle: bundle))
    }

    /// The toasts that may put their button under the words at any size, in `language`: the star's ("Marked as best · now in Ready to post",
    /// Delete 2 other takes · 480 MB) and the editor's, as it opens with a new part and one recorded again.
    private func longTexts(in language: String) throws -> [(message: String, button: String)] {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        func text(_ key: String, _ arguments: CVarArg...) -> String {
            String(format: bundle.localizedString(forKey: key, value: nil, table: nil), locale: Locale(identifier: language), arguments: arguments)
        }
        return [
            (text("Marked as best · now in %@", text("Ready to post")), text("Delete %lld other takes · %@", 2, "480 MB")),
            (text("New part added. What you recorded again is in + › %@", text("Your takes")), text("Undo")),
        ]
    }

    @Test(arguments: ["de", "es", "it", "nl", "pt"])
    func wordsThatDontFitBesideTheButtonGoOverIt(language: String) throws {
        let (message, button) = try texts(in: language)
        let width = Self.widths[0], type = DynamicTypeSize.xxxLarge
        let line = height(of: words("A", at: type), width: width)
        #expect(height(of: toast(message, button, at: type), width: width) >= line + Self.padding + Self.underTheWords)
    }

    /// Every language, size and width: the pill is as tall as its words on two lines, or it has the button under them.
    @Test(arguments: [DynamicTypeSize.xLarge, .xxLarge, .xxxLarge])
    func noLanguageIsCutAtALargerTextSize(type: DynamicTypeSize) throws {
        for language in Bundle.main.localizations where language != "Base" {
            let (message, button) = try texts(in: language)
            for width in Self.widths {
                let twoLines = height(of: words("A\nA", at: type), width: width)
                let icon = UIFontMetrics(forTextStyle: .subheadline)
                    .scaledValue(for: 26, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type)))
                let title = UIHostingController(rootView: words(button, at: type).fixedSize()).sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
                // The pill's padding (9, 6), the two spaces (10) and the button's padding (14 a side).
                let room = width - 9 - 6 - 20 - icon - 28 - title
                let fits = room > 0 && height(of: words(message, at: type), width: room) <= twoLines + 0.5
                guard !fits else { continue }
                let shown = height(of: toast(message, button, at: type), width: width)
                #expect(shown > twoLines + Self.padding + 1, "\(language) at \(width) pt is cut: \(shown) pt tall")
            }
        }
    }

    /// Their words are whole in every language, width and size below the accessibility ones: on two lines beside the button, or over it.
    @Test(arguments: [DynamicTypeSize.xSmall, .large, .xLarge, .xxxLarge])
    func aLongButtonGoesUnderTheWordsAtAnySize(type: DynamicTypeSize) throws {
        let icon = UIFontMetrics(forTextStyle: .subheadline)
            .scaledValue(for: 26, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type)))
        for language in Bundle.main.localizations where language != "Base" {
            for (message, button) in try longTexts(in: language) {
                #expect(!message.contains("%") && !button.contains("%"), "\(language): \(message) | \(button)")
                for width in Self.widths {
                    let title = UIHostingController(rootView: words(button, at: type).fixedSize())
                        .sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
                    let beside = width - 9 - 6 - 20 - icon - 28 - title
                    let twoLines = height(of: words("A\nA", at: type), width: width)
                    let fits = beside > 0 && height(of: words(message, at: type), width: beside) <= twoLines + 0.5
                    let shown = height(of: toast(message, button, at: type, mayGoUnder: true), width: width)
                    // Over the button, the words have the pill's whole width.
                    let over = height(of: words(message, at: type), width: width - 9 - 6 - 10 - icon)
                    #expect(shown >= (fits ? Self.underTheWords : over + Self.underTheWords) - 0.5, "\(language) at \(width) pt is cut: \(shown) pt")
                }
            }
        }
    }

    /// What the editor says alone about a part recorded again fits the pill's two lines on an SE, no smaller than a toast may draw its words.
    @Test func aPartRecordedAgainFitsTwoLinesInEveryLanguage() throws {
        let font = UIFont.systemFont(ofSize: 15 * 0.87, weight: .semibold)
        for language in Bundle.main.localizations where language != "Base" {
            let bundle = try #require(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)))
            let format = bundle.localizedString(forKey: "What you recorded again isn’t in the video yet · + › %@", value: nil, table: nil)
            let message = String(format: format, bundle.localizedString(forKey: "Your takes", value: nil, table: nil))
            // The pill's padding (9, 16), its icon and the space beside it.
            let room = CGSize(width: Self.widths[0] - 9 - 16 - 10 - 26, height: .infinity)
            let needed = (message as NSString).boundingRect(with: room, options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
            // A script with taller letters than the font's own (Thai, Hindi, Arabic) still has two lines.
            let twoLines = ("\(message.prefix(3))\n\(message.prefix(3))" as NSString)
                .boundingRect(with: room, options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
            #expect(needed.height <= twoLines.height * 1.15, "\(language): \(message)")
        }
    }

    /// At the default size and smaller the pill is always the row, whatever it says; larger, where the words fit beside the button.
    @Test func theRowStaysWhereItWas() throws {
        let long = "The music, the captions and the voice-over stay where they were in the video"
        for type in [DynamicTypeSize.xSmall, .small, .medium, .large] {
            let twoLines = height(of: words("A\nA", at: type), width: 343)
            #expect(height(of: toast(long, "Move music along", at: type), width: 343) <= max(Self.underTheWords, twoLines + Self.padding) + 0.5)
        }
        for type in [DynamicTypeSize.large, .xLarge, .xxxLarge] {
            #expect(height(of: toast("Duplicated", "Undo", at: type), width: 343) <= 58, "\(type)")
        }
    }

    /// A message alone (no button) at the accessibility sizes takes the lines it needs: two cut "Marquée comme la meilleure" to
    /// "Marquée comme la me…" at the largest.
    @Test func aMessageAloneIsNeverCutAtTheAccessibilitySizes() throws {
        let type = DynamicTypeSize.accessibility5
        let icon = UIFontMetrics(forTextStyle: .subheadline)
            .scaledValue(for: 26, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(type)))
        for language in Bundle.main.localizations where language != "Base" {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let message = String(localized: "Marked as best", bundle: bundle)
            for width in Self.widths {
                // The pill's padding (9, 16) and the space beside the icon (10); 4 pt to spare, so a rounding never asks for a line more.
                let room = width - 9 - 16 - 10 - icon + 4
                let needed = height(of: words(message, at: type), width: room)
                #expect(height(of: toast(message, nil, at: type), width: width) >= needed, "\(language) at \(width) pt is cut")
            }
        }
    }

    /// The pictures of these toasts in German, Arabic and English on both widths, at the default size and the largest before the accessibility
    /// ones, when `TEST_RUNNER_CUE_TOAST_DIR=<folder>` asks for them.
    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["CUE_TOAST_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for language in ["de", "ar", "en"] {
            let toasts = [try texts(in: language)] + (try longTexts(in: language))
            for (index, texts) in toasts.enumerated() {
                for (width, type) in Self.widths.flatMap({ width in [DynamicTypeSize.large, .xxxLarge].map { (width, $0) } }) {
                    let renderer = ImageRenderer(content: toast(texts.message, texts.button, at: type, mayGoUnder: index > 0)
                        .environment(\.layoutDirection, language == "ar" ? .rightToLeft : .leftToRight)
                        .environment(\.colorScheme, .dark)
                        .frame(width: width).padding(16).background(Color.black))
                    renderer.scale = 2
                    let image = try #require(renderer.uiImage)
                    // Drawn again: the renderer's own image has no PNG on the Simulator.
                    let png = UIGraphicsImageRenderer(size: image.size).pngData { _ in image.draw(at: .zero) }
                    try png.write(to: URL(filePath: folder).appending(path: "\(language)-\(index)-\(Int(width))-\(type).png"))
                }
            }
        }
    }
}
