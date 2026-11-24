//
//  ToastHost.swift
//  Cue Studio
//

import SwiftUI

/// Shows the current toast over the view. Apply it to every full-screen container (root, prompter)
/// so the toast is visible above covers, and to a sheet whose own actions say something (`inSheet`): while that sheet is up, it shows the
/// toast instead of the root and the prompter, as the editor's host does while the editor is up (`ToastService.frontHosts`).
struct ToastHost: ViewModifier {
    var inSheet = false
    /// The root's host: on an iPad, whose tab bar is at the top, the toast comes in below the tabs (`TopTabs`), not over them.
    var belowTopTabs = false

    /// Where the safe area of the view under the toast begins, in the window's coordinates (only measured for `belowTopTabs`).
    @State private var ownTop: CGFloat?

    @Environment(ToastService.self) private var toast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let message = toast.message, inSheet || toast.frontHosts == 0 {
                    ToastView(
                        message: message, kind: toast.kind, action: toast.action,
                        onAction: {
                            toast.action?.perform()
                            toast.dismiss()
                        },
                        secondaryAction: toast.secondaryAction,
                        onSecondaryAction: {
                            toast.secondaryAction?.perform()
                            toast.dismiss()
                        }
                    )
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.top, 8 + tabsBelow)
                    // Work under way that ends keeps its pill (`ToastService.pill`): only a new toast comes in anew.
                    .id(toast.pill)
                    .transition(.toast(reduceMotion: reduceMotion))
                    // A tap on the words lets a plain toast go; one with a button keeps it until its time is up, so a tap meant
                    // for the screen beneath never throws an Undo away.
                    .onTapGesture { if toast.action == nil { toast.dismiss() } }
                }
            }
            .onGeometryChange(
                for: CGFloat?.self, of: { belowTopTabs ? $0.frame(in: .global).minY + $0.safeAreaInsets.top : nil },
                action: { ownTop = $0 }
            )
            .animation(.spring(duration: 0.3), value: toast.message)
            .onAppear { if inSheet { toast.frontHostAppeared() } }
            .onDisappear { if inSheet { toast.frontHostDisappeared() } }
    }

    /// How far the iPad's top tabs reach below the root's safe area (0 on an iPhone, in a sheet, and with the tab bar hidden).
    private var tabsBelow: CGFloat {
        guard belowTopTabs, let ownTop, let contentTop = TopTabs.shared.contentTop else { return 0 }
        return max(0, contentTop - ownTop)
    }
}

extension View {
    func toastHost(inSheet: Bool = false, belowTopTabs: Bool = false) -> some View {
        modifier(ToastHost(inSheet: inSheet, belowTopTabs: belowTopTabs))
    }
}
