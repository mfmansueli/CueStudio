//
//  ShareQueueStep.swift
//  Cue Studio
//

import SwiftUI

/// 8.1 · Post to {network}: "1 OF 3", the bar, what to do there (the caption is copied and can be edited, the captions are in the video, and what
/// Send does by its route: the share sheet, or the app opening), the way back to Cue as iOS draws it, and **Send to {app}**, **Edit first**,
/// **Post later**. Post later is a menu: a reminder tonight, tomorrow or at a time the creator picks, or none; every choice leaves the network for
/// later, as before.
struct ShareQueueStep: View {
    @Bindable var flow: ShareFlow
    let queue: ShareQueue
    let network: ShareDestination
    /// How Send gets the video there (`ShareFlow.route(for:)`, with the post text as the step has it).
    let route: ShareRoute
    let hasCaptions: Bool
    /// Captions were asked for and the video has none: why, so the network isn't sent a video the creator thinks is captioned.
    var missingCaptions: String?

    @Environment(NotificationService.self) private var notifications
    @Environment(ToastService.self) private var toast
    @State private var picksTime = false

    private var subject: ReminderSubject { .share(takeID: queue.takeID, network: network) }

    private var item: ShareQueueItem { queue.items.first { $0.network == network } ?? ShareQueueItem(network: network, state: .pending) }

    var body: some View {
        if picksTime {
            // "Pick a date and time…": the date is this sheet's next step, with ‹ Back to the network's step.
            ReminderSheet(
                subject: subject, title: queue.title, startsPicking: true,
                onSet: { [toast] result in
                    flow.postLater(network)
                    ReminderFeedback.show(result, toast: toast)
                },
                onBack: { picksTime = false }
            )
            .padding(.top, 8)
        } else {
            stepContent
        }
    }

    private var stepContent: some View {
        VStack(spacing: 14) {
            header
            ShareQueueBar(items: queue.items, current: network).padding(.horizontal, Metrics.gutter)
            if flow.photosAreOff {
                PermissionNoticeCard(notice: .photos, settingsIdentifier: "shareFlow.photosOff.settings", onClose: flow.closePhotosNotice)
                    .accessibilityIdentifier("shareFlow.photosOff")
                    .padding(.horizontal, Metrics.gutter)
            }
            checklist
            // A Mac has no "◀ Cue Studio" in another app's corner: the way back the card draws is the iPhone's and the iPad's.
            if !ProcessInfo.processInfo.isiOSAppOnMac { reminder }
            VStack(spacing: 4) {
                Button { Task { await flow.send(to: network) } } label: { Text("Send to \(network.platform.label)").frame(maxWidth: .infinity) }
                    .buttonStyle(.cuePrimary(.large))
                    .accessibilityIdentifier("shareFlow.send")
                HStack {
                    Button { flow.editFirst() } label: { Self.rowWord("Edit first") }.accessibilityIdentifier("shareFlow.editFirst")
                    Spacer()
                    postLater
                }
                .cueFont(17, weight: .semibold)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 40)
                .frame(minHeight: Metrics.hitTarget)
            }
            .padding(.horizontal, Metrics.gutter)
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shareFlow.step")
    }

    private var postLater: some View {
        let calendar = Calendar.current
        return Menu {
            if let tonight = ReminderChoice.tonight.time(now: .now, calendar: calendar) {
                Button { remind(at: tonight) } label: { Label("Tonight · \(clock(tonight))", systemImage: "moon") }
                    .accessibilityIdentifier("shareFlow.remindTonight")
            }
            if let tomorrow = ReminderChoice.tomorrow.time(now: .now, calendar: calendar) {
                Button { remind(at: tomorrow) } label: { Label("Tomorrow · \(clock(tomorrow))", systemImage: "sunrise") }
                    .accessibilityIdentifier("shareFlow.remindTomorrow")
            }
            Button { picksTime = true } label: { Label("Pick a date and time…", systemImage: "calendar") }
                .accessibilityIdentifier("shareFlow.remindPick")
            Divider()
            Button { flow.postLater(network) } label: { Label("No reminder", systemImage: "bell.slash") }
                .accessibilityIdentifier("shareFlow.noReminder")
        } label: {
            Self.rowWord("Post later")
        }
        .accessibilityIdentifier("shareFlow.postLater")
    }

    /// Edit first and Post later: the words are what shows; a finger (and VoiceOver's outline) gets the 44 pt row they sit in.
    private static func rowWord(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .frame(minHeight: Metrics.hitTarget)
            .contentShape(Rectangle())
    }

    private func clock(_ time: LocalDateTime) -> String {
        (time.date(in: .current) ?? .now).formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(.interface))
    }

    /// The network waits for later, and the reminder is set for it (the toast says whether iOS took it).
    private func remind(at time: LocalDateTime) {
        // Taken now: leaving the network for later replaces this step, and the view's environment goes with it.
        let (notifications, toast, subject, title) = (notifications, toast, subject, queue.title)
        flow.postLater(network)
        Task {
            let result = await notifications.setReminder(subject, title: title, at: time)
            ReminderFeedback.show(result, toast: toast)
        }
    }

    private var header: some View {
        VStack(spacing: 2) {
            Text("\(queue.position(of: item)) OF \(queue.count)")
                .monoFont(size: 10.5, weight: .semibold).interfaceTracking(1).foregroundStyle(Palette.ink2)
                .accessibilityIdentifier("shareFlow.position")
            Text("Post to \(network.platform.label)").cueFont(.headline, weight: .semibold)
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 12) {
            // A video with no post text (a freestyle take) copies nothing, so it doesn't say so: the field below takes one.
            if !flow.caption.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark").cueFont(15, weight: .bold).foregroundStyle(Palette.successText).frame(width: 20)
                    Text("Caption copied · paste it in \(network.platform.label)").cueFont(16).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    // The words keep their place in the row (it is as tall as the line beside them); the button drawn over them is 44 pt
                    // tall round them, for a finger and for VoiceOver's outline.
                    Text("Copy again").hidden()
                        .overlay {
                            Button { flow.copy() } label: {
                                Text("Copy again").frame(minHeight: Metrics.hitTarget).contentShape(Rectangle())
                            }
                            .foregroundStyle(Palette.aiText)
                            .accessibilityIdentifier("shareFlow.copyAgain")
                        }
                        .cueFont(15)
                }
            }
            TextField("Post caption", text: $flow.caption, axis: .vertical)
                .cueFont(15)
                .lineLimit(1...3)
                .padding(12)
                .background(Palette.surface3, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.leading, 32)
                .accessibilityIdentifier("shareFlow.caption")
            if hasCaptions {
                row("checkmark", Palette.successText, "Your captions are in the video · keep auto captions off")
            } else if let missingCaptions {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "captions.bubble").cueFont(14, weight: .bold).foregroundStyle(Palette.warnText).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No captions on this video").cueFont(16).foregroundStyle(Palette.ink)
                        Text(missingCaptions).cueFont(.footnote).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("shareFlow.missingCaptions")
            }
            sendRows
        }
        .padding(16)
        .background(Palette.surface2, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, Metrics.gutter)
    }

    /// What Send does, as it happens on the iPhone (checked on an iPhone 15 Pro, 21/11/2026): the share sheet shows a few apps and keeps the
    /// rest behind More, at the end of the row; Instagram opens straight into Reels, after iOS asks whether it may paste what Cue left for it.
    @ViewBuilder
    private var sendRows: some View {
        let app = network.appName
        switch route {
        case .activitySheet:
            row("arrow.up.right", Palette.ink2, "In the share sheet, tap \(app)")
            hint("Don’t see \(app)? Swipe to the end, tap More")
        case .instagramHandoff, .shareKit:
            row("arrow.up.right", Palette.ink2, "\(app) opens with your video")
            if case .instagramHandoff = route { hint("When \(app) asks, tap Allow Paste") }
        case .saveAndOpen, .saveOnly:
            row("arrow.up.right", Palette.ink2, "Saved to Photos · pick the video in \(app)")
        }
    }

    /// A line under a row, for the detail that only matters if the iPhone does it.
    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text).cueFont(.subheadline).foregroundStyle(Palette.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 32)
            .padding(.top, -6)
    }

    private func row(_ symbol: String, _ tint: Color, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).cueFont(14, weight: .bold).foregroundStyle(tint).frame(width: 20)
            Text(text).cueFont(16).foregroundStyle(Palette.ink)
            Spacer(minLength: 0)
        }
    }

    /// "After posting, tap ◀ Cue Studio at the top left. We'll open Reels next." (the last one: "… to finish."), beside the way back as iOS
    /// draws it in the other app: the app's name, small, under the clock, with no button around it.
    private var reminder: some View {
        HStack(spacing: 12) {
            backLink
            Group {
                if let next = queue.next, next.network != network {
                    Text("After posting, tap ◀ Cue Studio at the top left. Cue opens \(Text(next.network.platform.label).foregroundStyle(Palette.accText)) next.")
                } else {
                    Text("After posting, tap ◀ Cue Studio at the top left to come back and finish.")
                }
            }
            .cueFont(15, weight: .semibold)
            .foregroundStyle(Palette.ink)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Palette.acc.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.acc.opacity(0.45), lineWidth: 1))
        .padding(.horizontal, Metrics.gutter)
        .accessibilityElement(children: .combine)
    }

    /// The corner of the other app's screen: the clock, and under it "◀ Cue Studio" in the status bar's small type. A picture (the text beside it
    /// says the same), so VoiceOver skips it.
    private var backLink: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "9:41").cueFont(14, weight: .semibold)
            // iOS's own breadcrumb: a small triangle and the app's name, mirrored in a right-to-left language as the status bar is.
            HStack(spacing: 2) {
                Image(systemName: "arrowtriangle.backward.fill").cueFont(7, weight: .bold)
                Text(verbatim: "Cue Studio").cueFont(11, weight: .medium)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Palette.surface3, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
    }
}
