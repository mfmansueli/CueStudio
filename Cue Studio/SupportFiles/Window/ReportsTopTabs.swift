//
//  ReportsTopTabs.swift
//  Cue Studio
//

import SwiftUI
import UIKit

/// On an iPad, a tab's content says where it begins under the top tab bar (`TopTabs`) while its tab is the selected one. Nothing on an
/// iPhone.
struct ReportsTopTabs: ViewModifier {
    let isSelected: Bool

    @State private var top: CGFloat?

    private static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    func body(content: Content) -> some View {
        if Self.isPad {
            content
                .onGeometryChange(
                    for: CGFloat.self, of: { $0.frame(in: .global).minY + $0.safeAreaInsets.top },
                    action: { measured in
                        top = measured
                        if isSelected { TopTabs.shared.report(measured) }
                    }
                )
                .onChange(of: isSelected) { _, selected in
                    if selected, let top { TopTabs.shared.report(top) }
                }
        } else {
            content
        }
    }
}

extension View {
    /// Says where this tab's content begins under the iPad's top tab bar while `isSelected`.
    func reportsTopTabs(isSelected: Bool) -> some View {
        modifier(ReportsTopTabs(isSelected: isSelected))
    }
}
