//
//  ShareOtherAppsRow.swift
//  Cue Studio
//

import SwiftUI

/// "Other apps" at the end of the networks in "Share to universe" (8.1): the system share sheet, for AirDrop, Messages, Files or any app that isn't
/// one of the networks. An action, not a network to tick: the share symbol where a network has its check, the same 64 pt row and mono line.
struct ShareOtherAppsRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "square.and.arrow.up")
                    .cueFont(16, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Other apps").cueFont(17).foregroundStyle(Palette.ink)
                    Text("AirDrop, Messages, Files…")
                        .monoFont(size: 10.5, weight: .medium)
                        .interfaceTracking(0.6)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("shareFlow.otherApps")
    }
}

#if DEBUG
#Preview {
    ShareOtherAppsRow {}
        .background(Palette.surface2)
        .padding()
        .background(Palette.sheetNight)
}
#endif
