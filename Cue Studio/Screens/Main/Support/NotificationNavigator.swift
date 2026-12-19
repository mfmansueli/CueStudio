//
//  NotificationNavigator.swift
//  Cue Studio
//

import Foundation

/// Takes a notification's destination to the screen it names, checking again that what it names is still there (a script deleted, a
/// network already posted, a tool no longer available): then the nearest useful place opens, with a line that says why. It only opens
/// screens: nothing records, edits, exports, writes, translates or posts until the creator does it there.
@MainActor
struct NotificationNavigator {
    let services: AppServices

    /// How long "That script is no longer in Cue" stays: it often comes up as Cue opens from the lock screen, when 2.4 s is gone before
    /// the creator has read it.
    static let goneDuration: Duration = .seconds(5)

    private var presentation: PresentationService { services.presentation }

    func go(to destination: NotificationDestination) async {
        if presentation.sheet != nil {
            // The sheet (a tool's introduction) leaves first: a cover or another sheet can't come up while it is still going.
            presentation.sheet = nil
            try? await Task.sleep(for: .milliseconds(450))
        }
        switch destination {
        case .script, .scriptEditor, .voiceFollowing, .takeReview, .takeEditor, .shareQueue, .takeInTakes:
            openProject(destination)
        case .nextAction:
            let next = await services.notifications.nextActionDestination()
            if next != .nextAction { await go(to: next) }
        default:
            openPlace(destination)
        }
    }

    /// A script, a take or a queue: opened when it is still there, else its list with a line.
    private func openProject(_ destination: NotificationDestination) {
        switch destination {
        case .script(let id), .voiceFollowing(let id):
            guard services.library.script(id: id) != nil else { return gone(String(localized: "That script is no longer in Cue")) }
            presentation.openScript(id)
        case .scriptEditor(let id):
            guard services.library.script(id: id) != nil else { return gone(String(localized: "That script is no longer in Cue")) }
            presentation.openScript(id, editing: true)
        case .takeReview(let id):
            guard let take = services.takes.take(id: id) else { return goneTake() }
            presentation.openReview(of: take)
        case .takeEditor(let id, let tool):
            guard let take = services.takes.take(id: id) else { return goneTake() }
            presentation.openReview(of: take, then: tool.map { .editTool($0) } ?? .edit)
        case .shareQueue(let takeID, let network):
            openQueue(takeID: takeID, network: network)
        case .takeInTakes(let id):
            // Gone: To finish, nothing lit, and the line that says why.
            let isHere = services.takes.take(id: id) != nil
            presentation.openTakes(landing: TakesLanding(takeID: isHere ? id : nil))
            if !isHere { goneTake() }
        default:
            break
        }
    }

    /// A place of the app: a sheet, a tab, a page of Settings.
    private func openPlace(_ destination: NotificationDestination) {
        switch destination {
        case .logbook(let entryID):
            presentation.selectedTab = .scripts
            presentation.logbookFocus = entryID.flatMap { id in services.logbook.waiting.contains { $0.id == id } ? id : nil }
            presentation.present(.logbook)
        case .suggestedIdea(let key):
            openIdea(key: key)
        case .ideas, .voiceSetup, .importWriting:
            openWriting(destination)
        case .remote:
            openSettings([.remote])
        case .safeZone:
            openSettings([.prompter, .safeZone])
        case .universe, .yearInReview:
            presentation.selectedTab = .profile
            presentation.profilePath = [destination == .universe ? .universe : .yearInReview]
        case .newScript:
            presentation.selectedTab = .scripts
            presentation.present(.newScript())
        case .notificationSettings:
            openSettings([.notifications])
        default:
            presentation.selectedTab = .scripts
            presentation.scriptsPath = []
        }
    }

    /// Whether the object a destination names is still there.
    func exists(_ destination: NotificationDestination) -> Bool {
        switch destination {
        case .script(let id), .scriptEditor(let id), .voiceFollowing(let id): services.library.script(id: id) != nil
        case .takeReview(let id), .takeEditor(let id, _), .takeInTakes(let id): services.takes.take(id: id) != nil
        case .shareQueue(let takeID, let network):
            services.shareQueue.queue(forTake: takeID).map { queue in network.map { waiting(queue).contains($0) } ?? !waiting(queue).isEmpty } ?? false
        case .logbook(let entryID): entryID.map { id in services.logbook.waiting.contains { $0.id == id } } ?? true
        case .suggestedIdea(let key): services.ideaSuggestions.idea(forKey: key) != nil
        case .ideas, .voiceSetup, .importWriting: opensWriting(destination)
        default: true
        }
    }

    // MARK: - Places

    /// The queue's next network, or the one named; a video already posted everywhere opens its review and says so.
    private func openQueue(takeID: UUID, network: ShareDestination?) {
        guard let take = services.takes.take(id: takeID) else { return goneTake() }
        guard let queue = services.shareQueue.queue(forTake: takeID), !waiting(queue).isEmpty else {
            presentation.openReview(of: take)
            services.toast.show(String(localized: "Already shared on the networks you chose"), duration: Self.goneDuration)
            return
        }
        if let network, waiting(queue).contains(network), queue.current?.network != network {
            presentation.openReview(of: take, then: .postLater(network))
        } else {
            presentation.openReview(of: take, then: .continueQueue)
        }
    }

    /// The idea goes into the card's field, ready to send; nothing is written until the creator sends it.
    private func openIdea(key: String) {
        presentation.selectedTab = .scripts
        presentation.scriptsPath = []
        guard let idea = services.ideaSuggestions.idea(forKey: key) else {
            services.toast.show(String(localized: "That idea isn’t here any more · try ↻ for another"), kind: .problem, duration: Self.goneDuration)
            return
        }
        // An idea with a brief goes in whole (title, angle, opening line), as "Start with it" puts it, so the script follows it.
        if idea.brief != nil {
            services.ideaDraft.use(idea)
            services.ideaSuggestions.selected(idea)
        } else {
            services.ideaDraft.text = idea.prompt
        }
        services.ideaDraft.length = idea.length
    }

    /// Whether a writing place can open now: Find inspiration always (its starters and Ultra AI's button need no Apple Intelligence); My Cue
    /// Voice's questions where something uses the voice or Ultra AI invites (as the page itself, `AIReach.voiceNeedsApple`); Import my writing
    /// only with Apple Intelligence (it reads the writing on this device, §57).
    private func opensWriting(_ destination: NotificationDestination) -> Bool {
        let reach = AIReach(aiStatus: services.aiStatus, ultra: services.ultra, starter: services.starter)
        switch destination {
        case .ideas: return true
        case .voiceSetup: return !reach.voiceNeedsApple
        default: return reach.apple
        }
    }

    /// Ideas, My Cue Voice and Import my writing, where they can open (`opensWriting`); otherwise Scripts opens and says why.
    private func openWriting(_ destination: NotificationDestination) {
        presentation.selectedTab = .scripts
        guard opensWriting(destination) else {
            presentation.scriptsPath = []
            // The real reason: Cue's switch, the iPhone, the iOS switch or a model getting ready.
            let reason = services.writer.drafting(in: []).reason ?? String(localized: "Apple Intelligence isn’t available on this iPhone right now")
            services.toast.show(reason, kind: .problem, duration: Self.goneDuration)
            return
        }
        switch destination {
        case .ideas: presentation.present(.ideas)
        case .voiceSetup: presentation.present(.voiceSetup)
        default: presentation.present(.importWriting)
        }
    }

    private func openSettings(_ path: [SettingsRoute]) {
        presentation.selectedTab = .settings
        presentation.settingsPath = path
    }

    private func waiting(_ queue: ShareQueue) -> [ShareDestination] {
        queue.items.filter { $0.state != .posted }.map(\.network)
    }

    private func gone(_ message: String) {
        presentation.selectedTab = .scripts
        presentation.scriptsPath = []
        services.toast.show(message, kind: .problem, duration: Self.goneDuration)
    }

    private func goneTake() {
        presentation.selectedTab = .takes
        services.toast.show(String(localized: "That recording is no longer in Cue"), kind: .problem, duration: Self.goneDuration)
    }
}
