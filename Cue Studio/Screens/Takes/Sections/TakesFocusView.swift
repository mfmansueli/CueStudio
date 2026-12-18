//
//  TakesFocusView.swift
//  Cue Studio
//

import SwiftUI

/// A moment of To finish on its own screen (6.2): "Show all 23 ›" opens every video of Editing, titled "Editing 23", with the network chips;
/// "Show these 14 videos" opens Waiting over a month the same way. ‹ goes back to To finish; once nothing is left here, it goes back by itself.
struct TakesFocusView: View {
    let focus: TakesFocus
    let viewModel: TakesViewModel
    let services: AppServices
    let layout: TakeLayout
    @Binding var reminding: TakeVideo?

    @State private var fan = FilterFanState()

    var body: some View {
        @Bindable var viewModel = viewModel
        let blocks = viewModel.blocks(for: focus)
        let total = blocks.first?.total ?? 0
        TakesCollection(
            blocks: blocks, layout: layout, viewModel: viewModel, services: services, fan: $fan, reminding: $reminding, showsTitles: false
        ) {
            TakesFilterChips(
                scope: nil, onClearScope: {}, platform: $viewModel.filter.platform, fan: $fan, options: viewModel.platformOptions
            )
            .padding(.horizontal, -Metrics.gutter)
            .padding(.vertical, -6)
            if blocks.isEmpty, let platform = viewModel.filter.platform {
                TakesEmptyHalf(
                    emptiness: .network(platform), shelf: .toFinish, onRecord: {}, onShowAll: { viewModel.filter.platform = nil }
                )
            }
        }
        .skyBackground()
        .navigationTitle(Text(verbatim: BidiText.list([focus.title, total.formatted(.number.locale(.interface))], separator: " ")))
        .toolbarTitleDisplayMode(.inline)
        // Everything here finished, deleted or filtered away: back to To finish, where the rest is.
        .onChange(of: blocks.isEmpty) { _, empty in if empty, viewModel.filter.platform == nil { viewModel.focus = nil } }
        .accessibilityIdentifier("takes.focus.\(focus.id)")
    }
}
