//
//  CaptionCollectionRendererTests.swift
//  Cue StudioTests
//

import CoreImage
import CoreText
import Foundation
import Testing
import UIKit
@testable import Cue_Studio

@MainActor
@Suite("Caption collection")
struct CaptionCollectionRendererTests {
    private let frame = CGSize(width: 1080, height: 1920)
    private let words = ["Sua", "ideia", "merece", "ganhar", "vida."]

    private var cue: CaptionCue {
        CaptionCue(words: words.enumerated().map { index, word in
            CaptionWord(text: word, start: Double(index) * 0.5, end: Double(index) * 0.5 + 0.4)
        })
    }

    @Test func theCatalogOffersEveryStyleByGroup() {
        #expect(CaptionTheme.catalog.count == 20)
        #expect(Set(CaptionTheme.allCases) == Set(CaptionTheme.catalog))
        for category in CaptionCategory.allCases { #expect(CaptionTheme.themes(in: category).count == 4) }
        #expect(CaptionSettings().theme == .cue)
        #expect(!CaptionSettings(theme: .clean).followsWords && !CaptionSettings(theme: .interview).followsWords)
        #expect(CaptionSettings(theme: .educational).followsWords)
    }

    @Test(arguments: CaptionTheme.allCases)
    func fontsAreBundledAndEveryActiveWordKeepsItsLayout(_ theme: CaptionTheme) throws {
        let settings = CaptionSettings(theme: theme)
        let font = CaptionFont.font(spec: settings.spec, size: 26, text: cue.text)
        // A bundled face, never the system's stand-in (whose names start with a dot).
        #expect(!font.fontName.hasPrefix("."), "\(theme): \(font.fontName)")
        let names: [CaptionTheme: String] = [
            .cue: "SpaceGrotesk", .impact: "Anton", .clean: "Inter", .pop: "Poppins", .editorial: "DMSerif", .educational: "Manrope",
        ]
        if let name = names[theme] { #expect(font.fontName.contains(name)) }
        if [.cue, .clean, .educational].contains(theme) {
            let axes = try #require(CTFontCopyVariation(font as CTFont) as? [NSNumber: NSNumber])
            #expect(axes[0x77676874]?.doubleValue == settings.spec.fontWeight)
        }
        let plain = try #require(CaptionCollectionRenderer.image(cue.text, settings: settings, frame: frame))
        let states = CaptionCollectionRenderer.overlays([cue], settings: settings, position: .bottom, frame: frame)
        #expect(Set(states.map(\.origin.x)).count == 1)
        #expect(Set(states.map(\.origin.y)).count == 1)
        #expect(Set(states.map(\.size.width)).count == 1)
        #expect(Set(states.map(\.size.height)).count == 1)
        for index in words.indices {
            let emphasis = WordEmphasis(words: words, index: index, style: .color(.yellow))
            let image = try #require(CaptionCollectionRenderer.image(cue.text, settings: settings, frame: frame, emphasis: emphasis))
            #expect(image.size == plain.size)
        }
        let output = URL.temporaryDirectory.appending(path: "caption-validation", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let emphasis = theme == .clean ? nil : WordEmphasis(words: words, index: 2, style: .color(.yellow))
        let sample = try #require(CaptionCollectionRenderer.image(cue.text, settings: settings, frame: frame, emphasis: emphasis))
        try #require(sample.pngData()).write(to: output.appending(path: "\(theme.rawValue).png"))
        Attachment.record(try #require(sample.pngData()), named: "\(theme.rawValue).png")
    }

    @Test func unknownWordTimingStillFollowsTheStyleByAnApproximation() {
        var estimated = cue
        estimated.words[1].isEstimated = true
        let settings = CaptionSettings()
        let states = CaptionCollectionRenderer.overlays([estimated], settings: settings, position: .bottom, frame: frame)
        #expect(states.count == words.count)
        #expect(states.allSatisfy { $0.litWord != nil })
    }

    @Test func aLineTypedWithStraySpacesOrWrittenFromScratchKeepsTheEffects() {
        let settings = CaptionSettings()
        var typed = CaptionRevision.retimed(cue, text: "Sua  ideia merece ganhar vida. ")
        // Every word still lights once, in order; the pauses between measured words stay plain.
        let lit = CaptionCollectionRenderer.overlays([typed], settings: settings, position: .bottom, frame: frame)
            .compactMap(\.litWord)
        #expect(lit == Array(words.indices))
        typed = CaptionCue(text: "Brand new line", start: 1, end: 3, origin: .manual)
        let states = CaptionCollectionRenderer.overlays([typed], settings: settings, position: .bottom, frame: frame)
        #expect(states.count == 3)
        #expect(states.allSatisfy { $0.litWord != nil })
    }

    @Test func aCorrectedLineStillLightsItsWordsOneByOne() {
        let settings = CaptionSettings()
        let original = CaptionCollectionRenderer.overlays([cue], settings: settings, position: .bottom, frame: frame)
        for text in ["Sua nova ideia merece ganhar vida.", "Sua ideia merece vida.", "Tua ideia merece ganhar vida."] {
            let revised = CaptionRevision.retimed(cue, text: text)
            #expect(!revised.needsTimingReview)
            #expect(revised.hasWordTiming)
            let states = CaptionCollectionRenderer.overlays([revised], settings: settings, position: .bottom, frame: frame)
            #expect(states.count > 1)
            #expect(states.contains { $0.litWord != nil })
        }
        #expect(original.count > 1)
    }

    @Test func gapsNeverPretendAWordIsBeingSpoken() {
        let states = CaptionCollectionRenderer.overlays([cue], settings: CaptionSettings(), position: .bottom, frame: frame)
        #expect(states.first { $0.span?.contains(0.45) == true }?.litWord == nil)
        #expect(states.first { $0.span?.contains(0.55) == true }?.litWord == 1)
    }

    @Test(arguments: CaptionTheme.allCases)
    func accentsAndAllSupportedScriptsRenderLocally(_ theme: CaptionTheme) throws {
        let samples = [
            "Your idea deserves life.", "Tu idea merece vivir.", "Votre idée mérite de vivre.", "La tua idea merita vita.", "Ide Anda layak hidup.",
            "Ação, coração, você, três.", "Übermäßig groß", "İstanbul güzel", "Ý tưởng của bạn", "今日は晴れです。", "你的想法值得实现。",
            "당신의 아이디어", "आपका विचार", "فكرتك تستحق الحياة", "ความคิดของคุณ",
        ]
        for sample in samples {
            let font = CaptionFont.font(spec: CaptionSettings(theme: theme).spec, size: 26, text: sample)
            #expect(font.pointSize == 26)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: sample, attributes: [.font: font]))
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
                #expect(!glyphs.contains(0), "Missing glyphs in \(theme.rawValue): \(sample)")
            }
            let image = try #require(CaptionCollectionRenderer.image(sample, settings: CaptionSettings(theme: theme), frame: frame))
            #expect(image.size.height > 0)
        }
    }

    @Test(arguments: CaptionTheme.allCases)
    func positioningAndMaximumSizeStayInsideSafeMargins(_ theme: CaptionTheme) {
        for size in [CGSize(width: 1080, height: 1920), CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1080)] {
            var settings = CaptionSettings(theme: theme)
            settings.sizeScale = 1.5
            settings.center = OverlayPoint(x: 0.99, y: 0.99)
            let safe = CaptionCollectionRenderer.contentRect(settings, frame: size).insetBy(dx: -1, dy: -1)
            let overlays = CaptionCollectionRenderer.overlays([cue], settings: settings, position: .bottom, frame: size)
            #expect(!overlays.isEmpty)
            for overlay in overlays {
                let rect = CGRect(x: overlay.origin.x, y: size.height - overlay.origin.y - overlay.size.height,
                                  width: overlay.size.width, height: overlay.size.height)
                #expect(safe.contains(rect))
            }
        }
    }

    // MARK: - A text's look copied onto the captions

    /// A look far from every preset's: serif, lavender, on a black pill.
    private var copiedLook: TextLook {
        TextLook(font: .dmSerif, weight: .regular, color: .lavender, background: .pill, backgroundColor: .black, hasShadow: false)
    }

    private func center(_ overlay: FrameOverlay) -> CGPoint {
        CGPoint(x: overlay.origin.x + overlay.size.width / 2, y: overlay.origin.y + overlay.size.height / 2)
    }

    @Test(arguments: [CaptionTheme.cue, .educational, .interview, .impact])
    func aCopiedLookKeepsThePlaceTheTimingAndTheRevealOfTheCollection(_ theme: CaptionTheme) throws {
        // A look an earlier version copied, on captions from before motion: drawn by the text renderer as it was.
        var settings = CaptionSettings.savedBeforeMotion(theme)
        settings.center = OverlayPoint(x: 0.5, y: 0.32)
        var copied = settings
        copied.customLook = copiedLook
        let preset = CaptionCollectionRenderer.overlays([cue], settings: settings, position: .bottom, frame: frame, animation: .highlight)
        let custom = CaptionCollectionRenderer.overlays([cue], settings: copied, position: .bottom, frame: frame, animation: .highlight)
        // The same states at the same times: the word said still lights (or the line still fades) as before.
        #expect(custom.map(\.span) == preset.map(\.span))
        #expect(custom.map { $0.lazyText?.emphasis?.index } == preset.map { $0.lazyText?.emphasis?.index })
        #expect(custom.first?.popScale == preset.first?.popScale && custom.first?.fadeIn == preset.first?.fadeIn)
        // At the height the creator put the captions, inside the safe area (a wider line is kept clear of the
        // platform's buttons the same way the preset's would be).
        let first = try #require(custom.first)
        let placed = try #require(preset.first)
        #expect(abs(center(first).y - center(placed).y) < 1)
        let safe = CaptionCollectionRenderer.contentRect(copied, frame: frame).insetBy(dx: -1, dy: -1)
        let box = CGRect(x: first.origin.x, y: frame.height - first.origin.y - first.size.height, width: first.size.width, height: first.size.height)
        #expect(safe.contains(box))
        // The line doesn't move from one word to the next, and each state is drawn at its measured size.
        #expect(Set(custom.map(\.origin.y)).count == 1 && Set(custom.map(\.size.width)).count == 1)
        for state in custom {
            let lazy = try #require(state.lazyText)
            #expect(lazy.collection?.customLook == copiedLook)
            let image = try #require(CaptionCollectionRenderer.image(lazy.text.text, settings: copied, frame: frame, emphasis: lazy.emphasis))
            #expect(image.size == state.size)
        }
    }

    /// A short sentence that its balanced wrap would put on more lines than the theme allows widens its lines instead of
    /// shrinking its type to a few points (Interview drew "Sua ideia merece ganhar vida." about 2 pt tall, in the preview and
    /// the export).
    @Test(arguments: CaptionTheme.allCases)
    func aSentenceThatWrapsTooMuchWidensBeforeItShrinks(_ theme: CaptionTheme) throws {
        let settings = CaptionSettings(theme: theme)
        let short = try #require(CaptionCollectionRenderer.image("Sua ideia", settings: settings, frame: frame))
        let sentence = try #require(CaptionCollectionRenderer.image("Sua ideia merece ganhar vida.", settings: settings, frame: frame))
        #expect(sentence.size.height >= short.size.height * 0.9, "\(theme): \(sentence.size) vs \(short.size)")
    }

    @Test func aCopiedLookIsDrawnInsteadOfThePreset() throws {
        let settings = CaptionSettings(theme: .cue)
        var copied = settings
        copied.customLook = copiedLook
        let preset = try #require(CaptionCollectionRenderer.image(cue.text, settings: settings, frame: frame)?.pngData())
        let custom = try #require(CaptionCollectionRenderer.image(cue.text, settings: copied, frame: frame)?.pngData())
        #expect(preset != custom)
        // The lit word takes the collection's highlight color.
        let emphasis = WordEmphasis(words: words, index: 2, style: .color(.yellow))
        var lime = copied
        lime.accent = .lime
        var peach = copied
        peach.accent = .peach
        let litLime = try #require(CaptionCollectionRenderer.image(cue.text, settings: lime, frame: frame, emphasis: emphasis)?.pngData())
        let litPeach = try #require(CaptionCollectionRenderer.image(cue.text, settings: peach, frame: frame, emphasis: emphasis)?.pngData())
        #expect(litLime != litPeach)
    }

    @Test func aCopiedLookKeepsTheCaptionsSizeNotTheTitles() throws {
        var copied = CaptionSettings(theme: .cue)
        var huge = copiedLook
        huge.sizeScale = 2.4
        copied.customLook = huge
        let text = CaptionCollectionRenderer.customCaption(cue.text, look: huge, settings: copied, frame: frame).text
        // Cue's 26 pt at the collection's scale, whatever the look's own scale says.
        #expect(abs(text.size - 26) < 0.001)
        copied.sizeScale = 1.5
        let bigger = CaptionCollectionRenderer.customCaption(cue.text, look: huge, settings: copied, frame: frame).text
        #expect(abs(bigger.size - 39) < 0.001)
    }

    @Test func aCopiedLookStaysInsideSafeMargins() {
        for size in [CGSize(width: 1080, height: 1920), CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1080)] {
            var settings = CaptionSettings(theme: .cue)
            settings.customLook = copiedLook
            settings.sizeScale = 1.5
            settings.center = OverlayPoint(x: 0.99, y: 0.99)
            let safe = CaptionCollectionRenderer.contentRect(settings, frame: size).insetBy(dx: -1, dy: -1)
            let overlays = CaptionCollectionRenderer.overlays([cue], settings: settings, position: .bottom, frame: size)
            #expect(!overlays.isEmpty)
            for overlay in overlays {
                let rect = CGRect(x: overlay.origin.x, y: size.height - overlay.origin.y - overlay.size.height,
                                  width: overlay.size.width, height: overlay.size.height)
                #expect(safe.contains(rect), "\(size)")
            }
        }
    }

    @Test func bothLanguagesOfBilingualCaptionsTakeTheCopiedLook() {
        var edit = TakeEdit(sourceDuration: 5, aspect: .portrait)
        edit.showsCaptions = true
        edit.captions = [cue]
        edit.captionCollection = CaptionSettings.savedBeforeMotion()
        edit.captionCollection?.customLook = copiedLook
        let line = TranslatedCaptionLine(cueIDs: [cue.id], sourceText: cue.text, text: "Your idea deserves life.", start: cue.start, end: cue.end)
        edit.captionTranslations = [CaptionTranslation(language: .english, lines: [line])]
        edit.captionDisplay = .bilingual(.english)
        let overlays = EditedComposition.captionOverlays(for: edit, frame: frame)
        let lines = Set(overlays.compactMap { $0.lazyText?.text.text })
        #expect(lines == [cue.text, "Your idea deserves life."])
        #expect(overlays.allSatisfy { $0.lazyText?.collection?.customLook == copiedLook })
    }

    @Test func settingsAndLegacyLooksSurviveSaving() throws {
        var edit = TakeEdit(sourceDuration: 5, aspect: .portrait)
        edit.captionCollection = CaptionSettings(theme: .editorial)
        edit.captionCollection?.sizeScale = 1.2
        edit.captionCollection?.accent = .lime
        edit.captionCollection?.center = OverlayPoint(x: 0.4, y: 0.6)
        edit.captions = [CaptionRevision.retimed(cue, text: "Sua ideia merece ganhar VIDA.")]
        let decoded = try JSONDecoder().decode(TakeEdit.self, from: JSONEncoder().encode(edit))
        #expect(decoded == edit)
        let snapshot = try JSONDecoder().decode(EditSnapshot.self, from: JSONEncoder().encode(EditSnapshot(edit)))
        #expect(snapshot.captionCollection == edit.captionCollection)
        let legacy = try JSONDecoder().decode(TakeEdit.self, from: Data(#"{"sourceDuration":5,"aspect":"9:16","captionStyle":"classic"}"#.utf8))
        #expect(legacy.captionCollection == nil)
        #expect(legacy.captionStyle == .classic)
    }
    /// A Hindi word ending a full line keeps its marks: TextKit pins the last mark of a word that only just fits to the line's
    /// edge and never draws it (the dot of "हैं" went in Bold, seen on an iPhone), so that line gets the room the mark needs,
    /// and the words stay on their lines.
    @Test func aMarkEndingAFullLineIsDrawn() throws {
        let text = "यह तीन आते हैं जिन्होंने"
        for theme in CaptionTheme.catalog {
            let layout = try #require(CaptionCollectionRenderer.layout(text, settings: CaptionSettings(theme: theme), frame: frame))
            #expect(!CaptionCollectionRenderer.pinsAMark(layout.manager, in: layout.container), "\(theme)")
            let mark = (layout.storage.string as NSString).range(of: "हैं").location + 2
            let glyph = layout.manager.glyphIndexForCharacter(at: mark)
            let line = layout.manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
            #expect(layout.manager.location(forGlyphAt: glyph).x < layout.container.size.width - 0.5, "\(theme): the mark is pinned")
            #expect(line.width > 0)
        }
        // Bold balances the sentence so "हैं" ends its first line.
        let bold = try #require(CaptionCollectionRenderer.layout(text, settings: CaptionSettings(theme: .bold), frame: frame))
        var lines: [String] = []
        bold.manager.enumerateLineFragments(forGlyphRange: bold.manager.glyphRange(for: bold.container)) { _, _, _, glyphs, _ in
            let characters = bold.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            lines.append((bold.storage.string as NSString).substring(with: characters).trimmingCharacters(in: .whitespaces))
        }
        #expect(lines == ["यह तीन आते हैं", "जिन्होंने"])
    }

    /// Vietnamese writes each syllable apart, so a short sentence isn't balanced as if each one were a word: « Có ý tưởng là tốt. »
    /// (four words in five syllables) went on three lines and split « ý tưởng » (the Vietnamese store picture, 19/11).
    @Test func aShortVietnameseSentenceIsNotBalancedBySyllables() throws {
        let text = "Có ý tưởng là tốt."
        let layout = try #require(CaptionCollectionRenderer.layout(text, settings: CaptionSettings(theme: .cue), frame: frame))
        var count = 0
        layout.manager.enumerateLineFragments(forGlyphRange: layout.manager.glyphRange(for: layout.container)) { _, _, _, _, _ in
            count += 1
        }
        #expect(count == 1)
        #expect(CaptionText.balanceCount(CaptionText.words(in: text), in: text) == 3)
        // Decomposed marks count too; French, Portuguese and Romanian letters don't.
        #expect(CaptionText.writesSyllablesApart(text.decomposedStringWithCanonicalMapping))
        for other in ["Sua ideia merece ganhar vida.", "Être prêt à côté.", "Să vedem mâine."] {
            #expect(!CaptionText.writesSyllablesApart(other), "\(other)")
            #expect(CaptionText.balanceCount(CaptionText.words(in: other), in: other) == CaptionText.words(in: other).count)
        }
    }

    /// A short sentence written without spaces is balanced on a phrase: TextKit breaks it at any character, and
    /// « アイデアが浮かぶ / のはうれしい。 » began its second line with a particle (the Japanese store picture, 19/11).
    @Test func aShortJapaneseSentenceBreaksBetweenPhrases() throws {
        let text = "アイデアが浮かぶのはうれしい。"
        #expect(CaptionText.phraseEnds(CaptionText.words(in: text), in: text) == [5, 10])
        #expect(CaptionText.phraseEnds(CaptionText.words(in: "Sua ideia merece"), in: "Sua ideia merece").isEmpty)
        let layout = try #require(CaptionCollectionRenderer.layout(text, settings: CaptionSettings(theme: .cue), frame: frame))
        var lines: [String] = []
        layout.manager.enumerateLineFragments(forGlyphRange: layout.manager.glyphRange(for: layout.container)) { _, _, _, glyphs, _ in
            let characters = layout.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            lines.append((layout.storage.string as NSString).substring(with: characters))
        }
        #expect(lines == ["アイデアが浮かぶのは", "うれしい。"])
    }

    /// A Chinese caption goes on a new line only between words: « 看着它变 / 成视频， » and « 对着提 / 词器读， » broke « 变成 » and
    /// « 提词器 » (the Chinese store pictures, 20/11).
    @Test func aChineseCaptionBreaksBetweenWords() throws {
        for text in ["看着它变成视频，", "对着提词器读，", "冒出一个想法，很开心。", "用我的口吻说出来。", "看著提詞機唸稿，", "想到一個點子，很開心。"] {
            let words = CaptionText.words(in: text)
            let ends = Set(CaptionText.phraseEnds(words, in: text))
            let layout = try #require(CaptionCollectionRenderer.layout(text, settings: CaptionSettings(theme: .cue), frame: frame))
            var breaks: [Int] = []
            layout.manager.enumerateLineFragments(forGlyphRange: layout.manager.glyphRange(for: layout.container)) { _, _, _, glyphs, _ in
                let characters = layout.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                breaks.append(NSMaxRange(characters))
            }
            for end in breaks.dropLast() {
                #expect(ends.contains(end), "\(text) breaks at \(end), inside a word of \(words)")
            }
        }
    }
}
