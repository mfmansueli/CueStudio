//
//  FlowLayoutTests.swift
//  Cue StudioTests
//

import SwiftUI
import Testing
@testable import Cue_Studio

/// A row of chips that holds the creator's own sentence (My Cue Voice, 16/12/2026).
@MainActor
@Suite("FlowLayout")
struct FlowLayoutTests {
    private let sentence = "Clique no link da bio e teste 14 dias grátis antes de decidir se quer ficar com a gente"

    private func size(_ view: some View, width: CGFloat) -> CGSize {
        let host = UIHostingController(rootView: view)
        return host.sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    @Test func aSentenceWiderThanTheRowWrapsInsideIt() {
        let chip = FilterChip(label: sentence, isSelected: true, systemImage: "checkmark", wraps: true)
        let row = size(FlowLayout { chip }, width: 320)
        #expect(row.width <= 320)
        #expect(row.height > Metrics.chipHeight * 1.5, "It shows more than one line")
    }

    @Test func aShortAnswerKeepsTheChipsHeight() {
        let chip = FilterChip(label: "See you Sunday", isSelected: true, systemImage: "checkmark", wraps: true)
        let name = FilterChip(label: "See you Sunday", isSelected: true, systemImage: "checkmark")
        #expect(abs(size(chip, width: 400).height - size(name, width: 400).height) <= 1)
        #expect(abs(size(FlowLayout { chip }, width: 320).height - size(FlowLayout { name }, width: 320).height) <= 1)
    }
}
