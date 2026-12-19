//
//  TakesShelfPicker.swift
//  Cue Studio
//

import SwiftUI

/// "To finish 5 | Finished 12" (6.2): the system's segmented control, the two halves of Takes with how many each holds for the network picked.
struct TakesShelfPicker: View {
    @Binding var shelf: TakeShelf
    let count: (TakeShelf) -> Int

    var body: some View {
        Picker("Videos", selection: $shelf) {
            ForEach(TakeShelf.allCases) { option in
                Text(option.label(count: count(option))).tag(option)
            }
        }
        .pickerStyle(.segmented)
        // Two segments side by side: past this size their words no longer fit, and the control would cut them.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityIdentifier("takes.shelf")
    }
}
