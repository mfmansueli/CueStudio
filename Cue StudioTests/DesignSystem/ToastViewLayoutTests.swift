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

    private func toast(_ message: String, _ button: String?, at type: DynamicTypeSize) -> some View {
        ToastView(message: message, action: button.map { ToastAction(title: $0) {} })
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

    /// The pictures of this toast in German and Arabic on both widths, at the default size and the largest before the accessibility
    /// ones, when `TEST_RUNNER_CUE_TOAST_DIR=<folder>` asks for them.
    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["CUE_TOAST_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for language in ["de", "ar", "en"] {
            let (message, button) = try texts(in: language)
            for width in Self.widths {
                for type in [DynamicTypeSize.large, .xxxLarge] {
                    let renderer = ImageRenderer(content: toast(message, button, at: type)
                        .environment(\.layoutDirection, language == "ar" ? .rightToLeft : .leftToRight)
                        .environment(\.colorScheme, .dark)
                        .frame(width: width).padding(16).background(Color.black))
                    renderer.scale = 2
                    let image = try #require(renderer.uiImage)
                    // Drawn again: the renderer's own image has no PNG on the Simulator.
                    let png = UIGraphicsImageRenderer(size: image.size).pngData { _ in image.draw(at: .zero) }
                    try png.write(to: URL(filePath: folder).appending(path: "\(language)-\(Int(width))-\(type).png"))
                }
            }
        }
    }
}
