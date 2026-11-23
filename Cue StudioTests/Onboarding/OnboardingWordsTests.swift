//
//  OnboardingWordsTests.swift
//  Cue StudioTests
//

import Testing
@testable import Cue_Studio

/// The pieces the welcome's title and the practice script (1.4) arrive in. In a language written without spaces they are set side by side with
/// nothing between them, so each piece keeps the spaces the text has (« Cue Studio 帮我 » read « CueStudio帮我 », and a Thai sentence
/// lost the space between its phrases, which changes what it says, QA 23/11/2026). Between spaces, the pieces are the words, as before.
@MainActor
@Suite("OnboardingWords")
struct OnboardingWordsTests {
    /// The practice script's texts in Chinese, Japanese and Thai (the catalog's), and a shorter one of each.
    private let unspaced = [
        "Cue Studio 帮我写好它",
        "Cue Studio 帮我写好它，用跟着我声音走的提词器读出来，并直接在这里录制。分享之前，我还能加上自动字幕、剪辑我的镜头。",
        "Cue Studio 幫我寫好它，用跟著我聲音走的提詞機讀出來，並直接在這裡錄影。",
        "Cue Studioなら、書くことも、声に合わせて進むプロンプターで読むことも、ここで録画することもできます。",
        "มีไอเดียก็ดีแล้ว แต่ได้เห็น",
        "มีไอเดียก็ดีแล้ว แต่ได้เห็นมันกลายเป็นวิดีโอยิ่งดีกว่า",
        "Cue Studio ช่วยให้เราเขียน อ่านด้วยเทเลพรอมพ์เตอร์ที่ตามเสียงของเรา และอัดได้ที่นี่เลย",
    ]

    @Test func unspacedPiecesPutTogetherAreTheTextAsWritten() {
        for text in unspaced {
            #expect(OnboardingWords.isUnspaced(text))
            let pieces = OnboardingWords.pieces(of: text)
            #expect(pieces.joined() == text, "\(pieces)")
            // Still word by word, so the words arrive one at a time and a line can break between them.
            #expect(pieces.count > 1, "\(pieces)")
            #expect(pieces.allSatisfy { !($0.first?.isWhitespace ?? true) }, "no piece starts with a space: \(pieces)")
        }
    }

    /// A space before the first word is not drawn.
    @Test func aSpaceBeforeTheFirstWordGoes() {
        let pieces = OnboardingWords.pieces(of: " Cue Studio 帮我写好它")
        #expect(pieces.joined() == "Cue Studio 帮我写好它", "\(pieces)")
    }

    /// English (and every language with spaces) is cut at its spaces, with nothing kept around the words: the layout puts the room between them.
    @Test func spacedPiecesAreTheWordsBetweenSpaces() {
        let text = "An idea is good. Seeing it become a video is even better."
        #expect(!OnboardingWords.isUnspaced(text))
        #expect(OnboardingWords.pieces(of: text) == ["An", "idea", "is", "good.", "Seeing", "it", "become", "a", "video", "is", "even", "better."])
        #expect(OnboardingWords.pieces(of: "A teleprompter made for your creative universe.") == [
            "A", "teleprompter", "made", "for", "your", "creative", "universe.",
        ])
    }
}
