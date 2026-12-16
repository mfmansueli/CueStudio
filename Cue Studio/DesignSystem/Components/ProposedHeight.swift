//
//  ProposedHeight.swift
//  Cue Studio
//

import SwiftUI

/// Offers its one view `height` to choose by (a `ViewThatFits` takes its first choice only when it fits in it) and is as tall as
/// what was chosen, which may be taller: a `frame(maxHeight:)` would cut the pill around the taller choice.
struct ProposedHeight: Layout {
    var height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(offered(proposal.width)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: offered(bounds.width))
    }

    private func offered(_ width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width, height: height)
    }
}
