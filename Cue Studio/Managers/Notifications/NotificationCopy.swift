//
//  NotificationCopy.swift
//  Cue Studio
//

import Foundation

/// What every notification says (`NOTIFICATIONS.md` §2 lists the keys). Benefit first, one action, a light touch of Cue's sky; never guilt,
/// "we miss you", urgency that isn't real, a word about how someone looks, or a promise of views. A project's title appears only with
/// `showsTitles` (no setting turns it on since 22/10/2026: notifications say "your script"); script text, comments and imported writing never do.
nonisolated enum NotificationCopy {
    // MARK: - Automatic

    static func content(for subject: NotificationSubject, showsTitles: Bool) -> NotificationContent {
        switch subject {
        case .project(let campaign, let title, let network):
            return project(campaign, title: showsTitles ? quoted(title) : nil, network: network)
        case .parts(let count):
            return NotificationContent(
                title: String(localized: "Your \(count) parts are safe in Takes"),
                body: String(localized: "Put them together in one tap, then share.")
            )
        case .partsToRecord:
            return NotificationContent(
                title: String(localized: "Record what’s left of your video"),
                body: String(localized: "Your parts are safe in Takes. Pick up where you stopped.")
            )
        case .entryPoint:
            return NotificationContent(
                title: String(localized: "Room for one more star"),
                body: String(localized: "Start your next video from an idea, a format or a blank page.")
            )
        case .idea(let topic):
            if showsTitles, let topic {
                return NotificationContent(
                    title: String(localized: "A fresh idea for your next video"),
                    body: String(localized: "Cue has an idea about \(topic) for you. Nothing is written until you pick it.")
                )
            }
            return NotificationContent(
                title: String(localized: "A fresh idea for your next video"),
                body: String(localized: "Cue has an idea for one of your topics. Nothing is written until you pick it.")
            )
        case .feature(let feature):
            return NotificationContent(title: feature.notificationTitle, body: feature.notificationBody)
        case .yearReview:
            return NotificationContent(
                title: String(localized: "Your year in review is here"),
                body: String(localized: "Every star you lit this year, in one story to watch and share.")
            )
        case .whatsNew:
            return NotificationContent(
                title: String(localized: "Something new in Cue"),
                body: String(localized: "This update brings a new tool. Tap to see what it can do for your videos.")
            )
        }
    }

    private static func project(_ campaign: NotificationCampaign, title: String?, network: ShareDestination?) -> NotificationContent {
        switch campaign {
        case .firstRecording:
            NotificationContent(
                title: String(localized: "Your first script is ready to read"),
                body: String(localized: "Read it on the teleprompter and record. Your first star is one take away.")
            )
        case .unfinishedScript:
            NotificationContent(
                title: title.map { String(localized: "\($0) has a beginning") } ?? String(localized: "Your script has a beginning"),
                body: String(localized: "The first lines are written. Open it and see where they go next.")
            )
        case .readyToRecord:
            NotificationContent(
                title: String(localized: "Ready to say out loud"),
                body: title.map { String(localized: "\($0) is written. All it needs now is your voice.") }
                    ?? String(localized: "Your script is written. All it needs now is your voice.")
            )
        case .recordingToFinish:
            NotificationContent(
                title: String(localized: "Your take is safe in Takes"),
                body: String(localized: "Add captions or a trim, or share it just as it is.")
            )
        case .incompleteSharing:
            NotificationContent(
                title: network.map { String(localized: "Next stop: \($0.platform.label)") } ?? String(localized: "Your video has more stops"),
                body: String(localized: "Your video is ready for the platforms you picked. Tap for the next one.")
            )
        case .savedIdea:
            NotificationContent(
                title: String(localized: "An idea from your Logbook"),
                body: String(localized: "You caught it for later. See if it’s ready to become a script.")
            )
        default:
            content(for: .entryPoint, showsTitles: false)
        }
    }

    // MARK: - Set by the creator

    /// - Parameters:
    ///   - partsApart: a take's reminder whose video is in parts not put together yet says so.
    ///   - partsToRecord: and words of its script are still to record (one part so far, too): it asks for them, as the campaign does.
    static func reminder(
        _ subject: ReminderSubject, title: String, showsTitles: Bool, partsApart: Bool = false, partsToRecord: Bool = false
    ) -> NotificationContent {
        let named = showsTitles && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? quoted(title) : nil
        switch subject {
        case .script:
            return NotificationContent(
                title: named.map { String(localized: "Back to \($0)") } ?? String(localized: "Back to your script"),
                body: String(localized: "Here’s the reminder you set. Your script is ready to edit or record.")
            )
        case .take where partsApart && partsToRecord:
            return NotificationContent(
                title: String(localized: "Record what’s left of your video"),
                body: String(localized: "Your parts are safe in Takes. Pick up where you stopped.")
            )
        case .take where partsApart:
            return NotificationContent(
                title: named.map { String(localized: "Back to \($0)") } ?? String(localized: "Back to your video"),
                body: String(localized: "Here’s the reminder you set. Your parts are ready to put together.")
            )
        case .take:
            return NotificationContent(
                title: named.map { String(localized: "Back to \($0)") } ?? String(localized: "Back to your take"),
                body: String(localized: "Here’s the reminder you set. Your take is ready to edit or share.")
            )
        case .share(_, let network):
            return NotificationContent(
                title: String(localized: "Time for \(network.platform.label)"),
                body: named.map { String(localized: "You chose Post later. \($0) is saved and ready for this step.") }
                    ?? String(localized: "You chose Post later. Your video is saved and ready for this step.")
            )
        }
    }

    static var routine: NotificationContent {
        NotificationContent(
            title: String(localized: "It’s your creation time"),
            body: String(localized: "You set this time to create. Cue opens on your next step.")
        )
    }

    static func exportReady(savedToPhotos: Bool) -> NotificationContent {
        NotificationContent(
            title: String(localized: "Your video is ready"),
            body: savedToPhotos
                ? String(localized: "Saved to Photos. Share it from Cue and light up a new star.")
                : String(localized: "Share it from Cue and light up a new star.")
        )
    }

    /// “3 morning habits”, in the interface's quotation marks.
    private static func quoted(_ title: String) -> String {
        let locale = InterfaceLocale.current ?? .current
        let open = locale.quotationBeginDelimiter ?? "“"
        let close = locale.quotationEndDelimiter ?? "”"
        return open + title.trimmingCharacters(in: .whitespacesAndNewlines) + close
    }
}
