//
//  PresentationService.swift
//  Cue Studio
//

import Foundation
import SwiftUI

/// App-wide navigation state, so any screen can open a script, the prompter or a creation sheet
/// without knowing who presents it.
@MainActor
@Observable
final class PresentationService {
    var selectedTab: AppTab = .scripts
    var scriptsPath: [ScriptRoute] = []
    var settingsPath: [SettingsRoute] = []
    /// The Profile tab's pages opened from elsewhere (a notification's "Your universe").
    var profilePath: [ProfileRoute] = []
    /// The Logbook note to bring into view when the Logbook opens (a notification about it); the Logbook clears it.
    var logbookFocus: UUID?
    var sheet: AppSheet? {
        didSet { if oldValue != nil, sheet == nil { sheetClosedAt = .now } }
    }
    /// When the last sheet was closed: a full-screen cover asked for while one is still leaving never shows (`showPaywall`).
    @ObservationIgnored private var sheetClosedAt: Date?
    /// Takes opens filtered this way (from "Your universe"); Takes takes it and clears it.
    var takesRequest: TakesRequest?
    /// Takes opens on one video, lit for a moment (a reminder about it), or on To finish when it is gone; Takes takes it and clears it.
    var takesLanding: TakesLanding?
    var prompter: PrompterLaunch?
    /// The take whose review is on screen (`TakeReviewView` sets it): a notification about that take doesn't open it a second time, which
    /// came back after the creator closed it (B18).
    var reviewOnScreen: UUID?
    /// Cue Pro over the whole app, from somewhere that isn't a sheet (the dock's writer chip when Ultra AI's free scripts are used up).
    var paywall: PaywallContext?
    /// This device is the remote of a teleprompter on another one.
    var showsRemoteController = false
    /// Find (⌘F in the iPad's menu bar) asked for Scripts' search: Scripts opens it and clears this.
    var wantsScriptsSearch = false
    /// How many screens ask for the tab bar to be out of the way (the script page, a list in selection mode).
    private(set) var tabBarHiders = 0

    /// The floating tab bar is hidden while a screen asks for it.
    var hidesTabBar: Bool { tabBarHiders > 0 }

    func hideTabBar() { tabBarHiders += 1 }

    func showTabBar() { tabBarHiders = max(0, tabBarHiders - 1) }

    // MARK: - Actions

    /// Cue Pro over the whole app. A sheet still up or still leaving (the Logbook's Write, the brand brief's ad) goes first: SwiftUI never
    /// shows a full-screen cover asked for meanwhile.
    func showPaywall(_ context: PaywallContext) {
        let sheetLeaving = sheet != nil || sheetClosedAt.map { Date.now.timeIntervalSince($0) < Self.sheetExit } == true
        guard sheetLeaving else {
            paywall = context
            return
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.sheetExit))
            self?.paywall = context
        }
    }

    /// How long a sheet takes to leave.
    private static let sheetExit: TimeInterval = 0.6

    /// Opens the script's page. `animated: false` puts it there without the push: under the idea's star, where nobody sees it come.
    func openScript(_ id: UUID, editing: Bool = false, writing: ScriptRequest? = nil, animated: Bool = true) {
        sheet = nil
        selectedTab = .scripts
        let path = [ScriptRoute(scriptID: id, startsEditing: editing || writing != nil, writing: writing)]
        if animated {
            scriptsPath = path
        } else {
            withoutAnimation { scriptsPath = path }
        }
    }

    /// Back to Scripts' list from whatever is open on it. `animated: false` for a page taken away under the idea's star.
    func showScriptsList(animated: Bool = true) {
        if animated {
            scriptsPath = []
        } else {
            withoutAnimation { scriptsPath = [] }
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// - Parameter platform: the network to record for (a Retake of a video keeps its own); nil, the script's.
    /// - Parameter startsAtTheTop: the whole script again, instead of where its takes stopped.
    /// - Parameter video: the video the takes go in (an older card's in Takes), where its own takes stopped; nil, the script's newest.
    func openPrompter(scriptID: UUID?, mode: PrompterMode, platform: Platform? = nil, startsAtTheTop: Bool = false, video: UUID? = nil) {
        sheet = nil
        prompter = PrompterLaunch(scriptID: scriptID, mode: mode, platform: platform, startsAtTheTop: startsAtTheTop, video: video)
    }

    /// A part still to record of `video` (Before you edit's Record, from outside the recorder): the recorder with the text at `part`
    /// ("Picking up the part still to record"), whichever part its takes would have gone on with.
    func recordPart(at part: ScriptPlace, ofVideo video: UUID, scriptID: UUID, platform: Platform?) {
        sheet = nil
        prompter = PrompterLaunch(scriptID: scriptID, mode: .selfie, platform: platform, video: video, part: part)
    }

    func openReview(of take: Take, then action: ReviewLaunchAction? = nil) {
        sheet = nil
        // Already there: the export it tells about, or the queue's "Continue posting" card, is on the review the creator sees.
        guard reviewOnScreen != take.id || !(action == nil || action == .continueQueue) else { return }
        prompter = PrompterLaunch(scriptID: take.scriptID, mode: .selfie, platform: take.platform, reviewTakeID: take.id, reviewAction: action)
    }

    /// "See in Takes ›": the videos shared to a platform, or of a theme, in a year.
    func openTakes(_ request: TakesRequest) {
        sheet = nil
        takesRequest = request
        selectedTab = .takes
    }

    /// A reminder set from Takes: Takes on that video, lit for a moment (`TakesLanding`).
    func openTakes(landing: TakesLanding) {
        sheet = nil
        takesLanding = landing
        selectedTab = .takes
    }

    func present(_ sheet: AppSheet) {
        self.sheet = sheet
    }

    /// Tab bar selection. Record is not a destination: it opens "Start recording" and the current
    /// tab stays selected.
    func select(_ tab: AppTab) {
        if tab == .record {
            present(.startRecording)
        } else {
            selectedTab = tab
        }
    }

    /// The tabs are the screen in front: no sheet, recorder, remote or Cue Pro over them. The menu bar's app commands (New script, Find,
    /// the tabs, Start recording) work only then, so a key never replaces a sheet holding the creator's words.
    var isAtTabs: Bool {
        sheet == nil && prompter == nil && !showsRemoteController && paywall == nil
    }

    /// Find: Scripts' list, with its search field open and the keyboard in it.
    func openScriptsSearch() {
        selectedTab = .scripts
        scriptsPath = []
        wantsScriptsSearch = true
    }

    func closePrompter() {
        prompter = nil
    }

    /// Full screen, over everything: a remote only needs its buttons.
    func openRemoteController() {
        sheet = nil
        prompter = nil
        showsRemoteController = true
    }
}
