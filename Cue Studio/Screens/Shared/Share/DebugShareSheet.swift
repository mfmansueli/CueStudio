//
//  DebugShareSheet.swift
//  Cue Studio
//

#if DEBUG
import SwiftUI

/// The stand-in for the system share sheet in UI tests: "Complete" is an activity that accepted the file, "Cancel" is the sheet dismissed,
/// "Went to the app" is the creator coming back from an app whose extension never finished (Instagram's).
struct DebugShareSheet: View {
    let onFinish: (ActivityResult) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(verbatim: "Share sheet (test)").cueFont(.headline, weight: .semibold)
            Button { onFinish(.completed(activityType: "com.zhiliaoapp.musically.share")) } label: { Text(verbatim: "Complete") }
                .buttonStyle(.cuePrimary(.large))
                .accessibilityIdentifier("debug.share.complete")
            Button { onFinish(.cancelled) } label: { Text(verbatim: "Cancel") }
                .buttonStyle(.cueSecondary(.large))
                .accessibilityIdentifier("debug.share.cancel")
            Button { onFinish(.wentToAnotherApp(activityType: nil)) } label: { Text(verbatim: "Went to the app") }
                .buttonStyle(.cueSecondary(.large))
                .accessibilityIdentifier("debug.share.wentToApp")
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
#endif
