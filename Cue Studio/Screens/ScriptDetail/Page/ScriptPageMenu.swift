//
//  ScriptPageMenu.swift
//  Cue Studio
//

import SwiftUI

/// The ••• of the script page: Script details, Studio mode, Remind me… and Report a problem… (an email to Appolium Labs with
/// the script, App Review Guideline 1.2), then what every script menu has. Improve is on the page itself (its tools row), not here too.
struct ScriptPageMenu: View {
    let script: Script
    let folders: [String]
    let actions: ScriptActions
    let onDetails: () -> Void
    /// "Remind me…": a reminder to come back to this script.
    let onRemind: () -> Void

    @Environment(TopicTaggingService.self) private var tagging
    @Environment(ScriptLibraryService.self) private var library
    @Environment(ToastService.self) private var toast
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(action: onDetails) { Label("Script details", systemImage: "info.circle") }
        Button { actions.studio(script) } label: { Label("Studio mode", systemImage: "text.alignleft") }
        Button(action: onRemind) { Label("Remind me…", systemImage: "bell") }
            .accessibilityIdentifier("page.remindMe")
        if !tagging.topics.isEmpty {
            // Cue picked it on this iPhone; the creator has the last word.
            Menu {
                ForEach(tagging.topics) { topic in
                    Button {
                        library.setTopic(topic.id, of: script.id)
                    } label: {
                        if script.topic == topic.id { Label(topic.label, systemImage: "checkmark") } else { Text(topic.label) }
                    }
                }
                Button("No topic") { library.setTopic("", of: script.id) }
            } label: { Label("Topic", systemImage: "circle.hexagongrid") }
            .accessibilityIdentifier("page.topicMenu")
        }
        Button {
            SupportMailOpener.open(SupportMail.report(script), with: openURL, toast: toast)
        } label: {
            Label("Report a problem…", systemImage: "exclamationmark.bubble")
        }
        .accessibilityIdentifier("page.reportProblem")
        Divider()
        ScriptActionsMenu(script: script, folders: folders, actions: actions, showsOpeningActions: false)
    }
}
