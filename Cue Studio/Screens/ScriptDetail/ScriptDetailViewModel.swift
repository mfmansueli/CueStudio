//
//  ScriptDetailViewModel.swift
//  Cue Studio
//

import Foundation

/// Reading and editing one script. The words are written on the page (`page`), which saves them as the creator goes
/// (`ScriptDetailViewModel+Page`).
@MainActor
@Observable
final class ScriptDetailViewModel {
    enum Sheet: String, Identifiable {
        case destination, hooks, improve, details, scriptType
        /// "Remind me…": a reminder for this script.
        case reminder
        var id: String { rawValue }
    }

    let scriptID: UUID
    var sheet: Sheet?
    /// The script's one page: the words being written and the little states around them.
    var page = ScriptPageState()
    /// The title on the page, its own property: typing in it is seen only by what shows it (`ScriptPageHeader`), so each letter doesn't
    /// redraw the page under it (the length bar, the tools, the editor that measures the whole script), which made the field lag.
    var pageTitle = ""
    /// The pending save of what is being written on the page.
    var pageCommitTask: Task<Void, Never>?
    /// The format's structure, for the format it was made for (`structure`).
    @ObservationIgnored var structureKept: (type: ScriptType?, structure: ScriptStructure)?
    /// The length last measured, and of what (`zone`).
    @ObservationIgnored var zoneKept: (text: String, language: CueLanguage?, zone: LengthZone)?
    /// The language last read from the words, with how long they were and what their start said then (`detectedLanguage(in:)`).
    @ObservationIgnored var languageKept: (length: Int, quick: CueLanguage?, language: Locale.Language?)?
    /// The quick language of the words' start, and that start (`quickLanguage(of:)`).
    @ObservationIgnored var quickLanguageKept: (start: String, language: CueLanguage?)?
    /// The start of the words `quickLanguage` reads (`LanguageDetector.quickLanguage`: 700 characters, cues and all).
    static let languageKeyLength = 700
    /// The page's measures catching up with the words once the typing pauses (`wordsTyped()`).
    @ObservationIgnored var typingPauseTask: Task<Void, Never>?
    /// When the measures last caught up while the creator kept typing.
    @ObservationIgnored var measuredAt: ContinuousClock.Instant?
    /// Whether its takes stopped before the script's end (the page's "Continue").
    @ObservationIgnored var leftToRecord = TakesLeftToRecord()
    /// The model writing into the page, if it is.
    var pageWritingTask: Task<Void, Never>?
    /// The voice preview's "Without", being written (`prewriteNeutralVersion()`).
    @ObservationIgnored var neutralTask: Task<Void, Never>?
    /// What the AI is to write into the page when it opens (an idea sent from the card), and the
    /// same request kept for "Try again".
    var pendingRequest: ScriptRequest?
    /// The script the AI wrote, whole, while its words are still arriving on the page (saved already: leaving keeps all of it).
    var arrivedScript: GeneratedScript?
    /// The time iOS gives Cue in the background while a script is written (`ApplicationGrace`); a test stands in for it.
    var writingGrace: @MainActor () -> @MainActor () -> Void = { ApplicationGrace.begin(named: "Cue script") }
    /// The words shown to the creator, a few at a time; zero with Reduce Motion.
    let revealPause: Duration
    /// The paragraph to bring into view (a tap on a block of the Details sheet).
    var readScrollTarget: Int?
    var isNamingFolder = false
    var newFolderName = ""
    private(set) var runningTool: ScriptTool?
    /// Stops the touch-up rewriting the page (`touchingUp`), for its Stop.
    @ObservationIgnored private var cancelTouchUp: (() -> Void)?
    /// The touch-up whose words may land: one stopped, or followed by another, lands nowhere.
    @ObservationIgnored private var touchUpTicket: UUID?
    private(set) var hookRotation = 0
    /// Hooks written by the model for this script; nil until asked, or without Apple Intelligence.
    private(set) var generatedHooks: [String]?
    private(set) var isLoadingHooks = false
    /// The platform a "Make a version for…" copy is being written for.
    private(set) var versionInProgress: Platform?
    /// The page is on screen (it is made for the page that opens, and its view says when it leaves): a result that arrives after the creator
    /// left it names the script it was for (`sayResult`).
    var isOnScreen = true
    /// The window's undo history (the page hands it in, `ScriptDetailView`): an AI tool's rewrite of the whole script is a step there, which ⌘Z
    /// and the cues bar's ↶ take back (`ScriptDetailViewModel+RewriteUndo`).
    @ObservationIgnored weak var undoManager: UndoManager?
    /// The words the last rewrite (or its undo) left on the page, while ⌘Z can still take it back: an edit after it ends that.
    @ObservationIgnored var undoableRewrite: String?

    let library: ScriptLibraryService
    let takes: TakeLibraryService
    let preferences: PreferencesService
    let profile: CreatorProfileService
    let rules: PlatformRulesService
    let writer: ScriptWriting
    /// Writes the page when the request chose Ultra (`ScriptRequest.engine`); nil where Ultra can't be reached (previews, older tests).
    let ultra: UltraScriptWriting?
    let toast: ToastService
    /// Where the voice questions learn that a script was written in the creator's voice, or edited after.
    let voiceQuestions: VoiceQuestionScheduler?
    /// The idea's star while the AI writes into this page: it waits for the star to open the page, and an error is its exit.
    let transition: IdeaTransitionService?
    /// Where Cue's draft is kept until the script is recorded, to learn from what the creator changes.
    let draftLearning: DraftLearningService?
    /// The takes whose post the creator confirmed (`MilestoneService`): a video posted for one network stays there when the script moves.
    let sharedTakeIDs: () -> Set<UUID>
    /// The iPhone's own languages (`LanguageService.systemLanguages`): a script on Auto-detect is touched up in the creator's variant of its
    /// language, as it was written (`RewriteContext.sourceVariant`).
    let systemLanguages: () -> [String]

    init(
        scriptID: UUID,
        startsEditing: Bool = false,
        writing request: ScriptRequest? = nil,
        revealPause: Duration = .milliseconds(55),
        library: ScriptLibraryService,
        takes: TakeLibraryService,
        preferences: PreferencesService,
        profile: CreatorProfileService,
        rules: PlatformRulesService,
        writer: ScriptWriting,
        ultra: UltraScriptWriting? = nil,
        toast: ToastService,
        voiceQuestions: VoiceQuestionScheduler? = nil,
        transition: IdeaTransitionService? = nil,
        draftLearning: DraftLearningService? = nil,
        sharedTakeIDs: @escaping () -> Set<UUID> = { [] },
        systemLanguages: @escaping () -> [String] = { [] }
    ) {
        self.sharedTakeIDs = sharedTakeIDs
        self.systemLanguages = systemLanguages
        self.voiceQuestions = voiceQuestions
        self.draftLearning = draftLearning
        self.transition = transition
        self.scriptID = scriptID
        self.library = library
        self.takes = takes
        self.preferences = preferences
        self.profile = profile
        self.rules = rules
        self.writer = writer
        self.ultra = ultra
        self.toast = toast
        self.revealPause = revealPause
        pendingRequest = request
        loadPage(startsInDraft: startsEditing)
    }

    // MARK: - Reading

    var script: Script? { library.script(id: scriptID) }

    /// The words on the page (the ones arriving while the AI writes), the saved text before it loads.
    var workingText: String {
        page.isLoaded ? (page.revealed ?? page.text) : (script?.text ?? "")
    }

    /// The words as the page shows its measures of them (the length, the strip, which tools there are, the script's language): the
    /// page's own, but while the creator types as they were when the typing last paused (`ScriptPageState.measured`).
    /// What the tools work on is always `workingText`.
    var measuredText: String {
        page.isLoaded ? (page.revealed ?? page.measured) : (script?.text ?? "")
    }

    /// The format's structure, made once per format: each one is dozens of localized strings (its blocks, hooks and tools), and the page
    /// asks for it several times every time it is drawn.
    var structure: ScriptStructure {
        let type = script?.type
        if let kept = structureKept, kept.type == type { return kept.structure }
        let structure = type?.structure ?? .generic
        structureKept = (type, structure)
        return structure
    }

    /// What the Translate tool offers: every language but the one the script is written in.
    var translationLanguages: [CueLanguage] {
        let current = script?.language ?? detectedLanguage(in: measuredText).flatMap(CueLanguage.matching(language:))
        return CueLanguage.allCases.filter { $0 != current }
    }

    /// The script's language (Auto-detect when nil). Never translates the text.
    func setLanguage(_ language: CueLanguage?) {
        library.setLanguage(language, of: scriptID)
    }

    var preset: PlatformPreset {
        rules.preset(for: script?.platform ?? .tiktok, monetizationGoals: profile.profile.monetizationGoals)
    }

    /// The language whose pace times the script (`ReadTime.pace(for:)`): its own, or read from the words on the page, as the list does.
    var paceLanguage: CueLanguage? { script?.language ?? quickLanguage(of: measuredText) }

    var blocks: [ScriptBlock] {
        ScriptBlocks.blocks(for: measuredText, structure: structure, language: paceLanguage)
    }

    var summaries: [BlockSummary] { ScriptBlocks.summaries(of: blocks) }

    /// Kept while the words, the platform and the pace stay the same: the page and its bar both show it.
    var zone: LengthZone {
        // While "Without" is on the page, the bar measures the words shown.
        let (text, preset, language) = (previewedText ?? measuredText, preset, paceLanguage)
        if let kept = zoneKept, kept.text == text, kept.zone.preset == preset, kept.language == language { return kept.zone }
        let zone = LengthZone(text: text, preset: preset, language: language)
        zoneKept = (text, language, zone)
        return zone
    }

    /// Seconds the hook runs when it is too long.
    var hookOverrun: TimeInterval? { ScriptBlocks.hookOverrun(in: measuredText, structure: structure, language: paceLanguage) }

    var scriptTakes: [Take] { takes.takes(for: scriptID) }

    var currentHook: String { ScriptHook.text(of: workingText) }

    var hookOptions: [String] {
        generatedHooks ?? ScriptTextEditing.hookOptions(from: templateHooks, rotation: hookRotation, language: paceLanguage)
    }

    /// The format's ready-made hooks in the script's language (read from the words when the script doesn't say; the interface's when neither
    /// does): a hook is read to camera, so a Portuguese script never gets English ones because the app is in English.
    private var templateHooks: [String] {
        let language = script?.language ?? detectedLanguage(in: measuredText).flatMap(CueLanguage.matching(language:))
        return (script?.type?.structure(hooksIn: language) ?? ScriptStructure.generic(hooksIn: language)).hooks
    }

    /// Written by AI about a factual topic and not checked yet.
    var needsFactCheck: Bool { script?.factCheck ?? false }

    /// Whether Apple Intelligence can draft in this script's language, with why not: the tools that need the model say so before anything is
    /// sent (Improve's rows, the selection bar, Shorter, a version for another platform).
    var drafting: DraftingAvailability { writer.drafting(in: textLanguage.map { [$0] } ?? []) }

    var canDraft: Bool { drafting.isAvailable }

    /// Whether Apple Intelligence drafts in `language` (a Translate target), asked only of the language: nil when it does, or when the
    /// reason isn't the language (the whole sheet says that one).
    func draftingNote(for language: CueLanguage) -> String? {
        guard writer.drafting(in: language).cause?.isLanguage == true else { return nil }
        return String(localized: "Apple Intelligence can’t draft in it yet")
    }

    /// The tools of Improve: "In my voice" first, then the format's own. Every touch-up is Apple Intelligence's, on the iPhone or Private Cloud
    /// Compute, whoever wrote the script (owner, 01/11/2026: Ultra AI writes, it never touches up, so a script costs one writing); where it can't
    /// draft this script, only the tools that need no model are there. "3 new hooks" is never one of them: the tools row's Hook opens the same
    /// sheet, and the tip that the hook runs long opens it from here.
    var tools: [ScriptTool] {
        // Asked once: whether the model drafts asks the system (and reads the words' language).
        let canDraft = canDraft
        return ([.inMyVoice] + structure.tools).filter { $0 != .newHooks && (canDraft || !$0.needsLanguageModel) }
    }

    /// Improve has something to offer: a tool, or the tip that the hook runs long.
    var offersImprove: Bool { !tools.isEmpty || hookOverrun != nil }

    var rewriteContext: RewriteContext {
        RewriteContext(
            structure: structure,
            platform: script?.platform ?? .tiktok,
            idealRange: preset.idealRange,
            sourceLanguage: textLanguage,
            sourceVariant: script?.language == nil ? RewriteContext.autoVariant(of: textLanguage, among: systemLanguages()) : nil,
            voice: profile.profile.voice(inLanguage: textLanguage?.languageCode?.identifier, idea: workingText),
            // What every tool keeps, as the draft did: only while "Write in my voice" is on, as for a draft (§11, A2).
            rules: profile.writesInMyVoice ? profile.profile.voice.restrictionsOnly : nil,
            // A script that is no longer an ad (its format changed) is rewritten as what it is now.
            brand: script?.type == .ad ? script?.brand : nil
        )
    }

    /// The language the script is written in, as the model must keep it: the script's own, else read
    /// from its text (any language, not only the ones Cue offers).
    private var textLanguage: Locale.Language? {
        script?.language?.locale.language ?? detectedLanguage(in: measuredText)
    }

    /// The language the words are in, read once and kept while they stay the same text: reading a long script costs a recognizer for each
    /// of its sentences, and the page asks for it several times each time it is drawn (the tools, Fit, the AI bar), which made typing in
    /// an AI's script lag where a short one of the creator's didn't (the owner, 03/11/2026). Typing on keeps it; it is read again when the
    /// length moves by more than a fifth, or when the start of the words changed and a quick look at it (`quickLanguage`) no longer says
    /// the same language (a translation, another language pasted in).
    private func detectedLanguage(in text: String) -> Locale.Language? {
        let length = text.utf8.count
        if let kept = languageKept, kept.language != nil, abs(kept.length - length) <= kept.length / 5,
           quickLanguage(of: text) == kept.quick {
            return kept.language
        }
        let language = LanguageDetector.dominantLanguage(in: text)
        languageKept = (length, quickLanguage(of: text), language)
        return language
    }

    /// `LanguageDetector.quickLanguage` (the first 600 characters), kept while those stay the same: the length bar, the hooks and the
    /// blocks each ask for it every time the page is drawn.
    private func quickLanguage(of text: String) -> CueLanguage? {
        let start = String(text.prefix(Self.languageKeyLength))
        if let kept = quickLanguageKept, kept.start == start { return kept.language }
        let language = LanguageDetector.quickLanguage(in: text)
        quickLanguageKept = (start, language)
        return language
    }

    // MARK: - Destination

    /// The script moves to `platform` (its network chip, Details › Create for), and the video it had for the old network follows it unless it
    /// was posted or the new network already has one (`ScriptRecategorization`); versions for other networks stay. When a video was there, the
    /// toast says what became of it, with Undo (the script and its takes as they were, ★ included); without one, it says the new network.
    func setPlatform(_ platform: Platform) {
        sheet = nil
        guard let previous = script?.platform else { return }
        let shared = sharedTakeIDs()
        let change = ScriptRecategorization(
            takes: scriptTakes, from: previous, to: platform, wasPosted: { $0.isExported || shared.contains($0.id) }
        )
        library.update(scriptID) { $0.platform = platform }
        let before = takes.move(change.moving, to: platform)
        guard let message = change.message else {
            toast.show(String(localized: "Create for \(platform.destinationName)"))
            return
        }
        let (library, takes, scriptID) = (library, takes, scriptID)
        toast.show(message, action: ToastAction(title: String(localized: "Undo")) {
            library.update(scriptID) { $0.platform = previous }
            takes.restoreNetworks(before)
        })
    }

    // MARK: - Hooks

    /// The hook alone is replaced (`ScriptHook`): the rest of its paragraph, a disclosure and the cues around it stay, and Undo puts it back.
    func replaceHook(with hook: String) {
        guard let script else { return }
        let message = String(localized: "Hook replaced · ~\(DurationText.short(ReadTime.seconds(for: hook, language: paceLanguage)))")
        adopt(ScriptHook.replacing(in: script.text, with: hook), message: message)
    }

    /// "Pick a new hook": the model writes three for this script when it can; otherwise the
    /// format's own ideas.
    func openHooks() async {
        sheet = .hooks
        guard generatedHooks == nil else { return }
        await loadHooks()
    }

    func showMoreHooks() async {
        if canDraft {
            await loadHooks()
        } else {
            hookRotation += 1
        }
    }

    private func loadHooks() async {
        guard !isLoadingHooks, canDraft else { return }
        isLoadingHooks = true
        defer { isLoadingHooks = false }
        if let hooks = try? await writer.hooks(for: workingText, context: rewriteContext), !hooks.isEmpty {
            generatedHooks = hooks
        } else {
            generatedHooks = nil
            hookRotation += 1
        }
    }

    // MARK: - Fact check

    /// "I checked": the creator reviewed the claims of this version (recorded with the date, `FactReview`). An AI rewrite that changes the
    /// words brings the reminder back.
    func markFactChecked() {
        library.markFactChecked(scriptID)
        toast.show(String(localized: "Claims reviewed for this version"))
    }

    /// A copy the AI made of a script whose claims need (or needed) checking needs checking too.
    private var copiesNeedFactCheck: Bool { script.map { $0.factCheck || $0.factReview != nil } ?? false }

    // MARK: - Tools

    /// A touch-up is rewriting the page's words (a tool on the whole script, a selection, the voice): the page waits for it, so nothing typed
    /// meanwhile is written over or moves the words it rewrites (A13). A translation or a version makes a copy and leaves the page free.
    var isTouchingUp: Bool {
        page.isRewriting || runningTool.map { $0 != .translate && $0 != .newHooks } ?? false
    }

    /// Stop on a touch-up (the working toast's, the selection bar's): the model is let go, and whatever it answers after lands nowhere.
    func stopTouchingUp() {
        touchUpTicket = nil
        cancelTouchUp?()
        cancelTouchUp = nil
    }

    /// Runs the model's touch-up so Stop can end it. `working` shows that it runs, with Stop, until it answers. Nil when it was stopped,
    /// or when what it was asked about changed before it answered (the script's version, the page's words): its words then land nowhere.
    func touchingUp<Value: Sendable>(working: String? = nil, _ ask: @escaping @MainActor () async throws -> Value) async throws -> Value? {
        let ticket = UUID()
        touchUpTicket = ticket
        pauseNeutralVersion()
        let version = script?.version
        let words = page.text
        let job = Task { @MainActor in try await ask() }
        cancelTouchUp = { job.cancel() }
        var pill: UUID?
        if let working {
            toast.show(working, kind: .working, action: ToastAction(title: String(localized: "Stop")) { [weak self] in self?.stopTouchingUp() })
            pill = toast.pill
        }
        defer {
            if let pill { toast.endWorking(pill) }
            if touchUpTicket == ticket {
                touchUpTicket = nil
                cancelTouchUp = nil
            }
        }
        let value = try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
        guard touchUpTicket == ticket, !job.isCancelled, script?.version == version, page.text == words else { return nil }
        return value
    }

    func run(_ tool: ScriptTool, language: CueLanguage? = nil) async {
        guard runningTool == nil else { return }
        switch tool {
        case .newHooks:
            await openHooks()
        case .addDisclosure:
            guard !ScriptTextEditing.hasDisclosure(workingText) else {
                toast.show(String(localized: "Disclosure is already first"))
                return
            }
            adopt(
                ScriptTextEditing.addingDisclosure(to: workingText, language: script?.language),
                message: String(localized: "Disclosure added up front"), kind: .done
            )
        case .translate:
            // The target is always the creator's pick; there is no language to translate into by default.
            guard let language else { return }
            await translate(into: language)
        default:
            await rewrite(with: tool)
        }
    }

    /// What a tool wrote becomes the script's words, saved at once (a new version when takes were made
    /// from the old ones). The toast says what happened (Cue's ★ for its own writing), and its Undo puts the old words back; so do ⌘Z and the
    /// cues bar's ↶ while the page is as the tool left it (`registerRewrite`).
    private func adopt(_ text: String, message: String, kind: ToastKind = .cue, about title: String? = nil) {
        guard let script else { return }
        let before = RewriteState(text: script.text, version: script.version)
        let bumpsVersion = !scriptTakes.isEmpty
        library.update(scriptID) { script in
            script.text = text
            if bumpsVersion { script.version += 1 }
        }
        syncPage()
        sheet = nil
        if let after = self.script.map({ RewriteState(text: $0.text, version: $0.version) }) {
            registerRewrite(from: before, to: after, named: message)
        }
        let undo = ToastAction(title: String(localized: "Undo")) { [weak self] in
            self?.undoRewrite(back: before)
        }
        // A tool's rewrite took a while: it never takes an Undo's place, and names the script once the page is gone.
        if let title {
            sayResult(message, kind: kind, action: undo, about: title)
        } else {
            toast.show(message, kind: kind, duration: .seconds(4), action: undo)
        }
    }

    private func rewrite(with tool: ScriptTool) async {
        guard let title = script?.displayTitle else { return }
        if let reason = drafting.reason {
            toast.show(reason, kind: .problem)
            return
        }
        let before = workingText
        guard ReadTime.wordCount(in: before) > 0 else {
            toast.show(String(localized: "Write a few lines. Cue builds on them."), kind: .problem)
            return
        }
        runningTool = tool
        defer { runningTool = nil }
        do {
            let context = rewriteContext
            guard let result = try await touchingUp(working: String(localized: "Rewriting the script…"), { [writer] in
                try await writer.rewriteReported(before, with: tool, context: context)
            }) else { return }
            let notice = RewriteNotice.after(
                tool, before: before, result: result, done: doneMessage(for: tool), idealRange: preset.idealRange, language: paceLanguage
            )
            if notice.changesScript {
                // What the AI wrote changes the claims: whatever was checked before is to be checked again (decision 9).
                adopt(result.text, message: notice.message, about: title)
                library.flagForFactCheckAfterRewrite(scriptID)
            } else {
                sheet = nil
                sayResult(notice.message, kind: notice.kind, action: notice.kind == .problem ? retry { await $0.run(tool) } : nil, about: title)
            }
        } catch {
            sayFailure(error, about: title) { await $0.run(tool) }
        }
    }

    private func translate(into language: CueLanguage) async {
        guard let script else { return }
        let title = script.displayTitle
        // Apple Intelligence itself is told here; a language of the pair it can't take is named by the translation (both languages).
        if let reason = writer.drafting(in: []).reason {
            toast.show(reason, kind: .problem)
            return
        }
        guard ReadTime.wordCount(in: workingText) > 0 else {
            toast.show(String(localized: "Write a few lines. Cue builds on them."), kind: .problem)
            return
        }
        runningTool = .translate
        defer { runningTool = nil }
        do {
            var context = rewriteContext
            context.language = language
            let result = try await writer.rewriteReported(workingText, with: .translate, context: context)
            guard !result.isUntouched else {
                sayResult(String(localized: "Couldn’t draft it"), kind: .problem, action: retry { await $0.run(.translate, language: language) }, about: title)
                return
            }
            // A translation is a new script in the new language; the original stays as written. What the AI writes is a draft until the
            // creator says it is ready (the owner's call, 20/10/2026), and an Ultra AI draft stays one in any language.
            let translated = await translatedTitle(of: script.title, context: context)
            library.create(
                title: translated,
                text: result.text, platform: script.platform, type: script.type, folder: script.folder,
                factCheck: copiesNeedFactCheck, language: language, isFinished: false, draftedBy: script.draftedBy, brand: script.brand
            )
            sheet = nil
            // Not written (a full iPhone): the app says so (`RootView`), never that it was saved.
            guard !library.saveFailed else { return }
            var message = String(localized: "\(language.localizedName) version saved")
            if result.leftAsWritten > 0 {
                message += " · " + String(localized: "\(result.leftAsWritten) of \(result.parts) parts left as written")
            }
            sayResult(message, kind: .cue, about: title, away: Self.versionSaved(language.localizedName, of: title))
        } catch {
            sayFailure(error, about: title) { await $0.run(.translate, language: language) }
        }
    }

    /// The copy's title in its own language, asked of the same writer as the words: "Title (Portuguese (Brazil))" read as the source's words with
    /// a language glued on (owner, 17/12/2026). The source's title as it is when the writer can't (the copy says its language in its words).
    private func translatedTitle(of title: String, context: RewriteContext) async -> String {
        let source = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, let result = try? await writer.rewriteReported(source, with: .translate, context: context), !result.isUntouched else {
            return source
        }
        let line = ScriptPromptBuilder.cleanTitle(result.text, language: context.language?.locale.language)
        return line.isEmpty ? source : line
    }

    // MARK: - Versions

    /// "Make a version for…": a copy fitted to another platform's length and pace, with its preset.
    func makeVersion(for platform: Platform) async {
        guard let script, versionInProgress == nil else { return }
        // Told before "Drafting the … version…", not after it.
        if let reason = drafting.reason {
            toast.show(reason, kind: .problem)
            return
        }
        versionInProgress = platform
        let title = script.displayTitle
        // The ring turns while the version is written; what came of it takes its place, and a stop lets it go.
        let work = toast.showWorking(String(localized: "Drafting the \(platform.label) version…"))
        defer {
            versionInProgress = nil
            toast.endWorking(work)
        }
        do {
            var context = rewriteContext
            context.platform = platform
            let range = rules.preset(for: platform, monetizationGoals: profile.profile.monetizationGoals).idealRange
            context.idealRange = range
            // The words on the page, the last one typed included (saved a second later).
            let result = try await writer.rewriteReported(workingText, with: .fitToTime, context: context)
            library.create(
                title: String(localized: "\(script.displayTitle) (\(platform.label))"),
                text: result.text, platform: platform, type: script.type, folder: script.folder,
                factCheck: copiesNeedFactCheck, language: script.language, isFinished: false, draftedBy: script.draftedBy, brand: script.brand
            )
            guard !library.saveFailed else { return }
            var message = String(localized: "\(platform.label) version saved")
            // The version is the script as the platform's length asks it, or says how far it got.
            if let length = RewriteNotice.lengthNote(words: ReadTime.wordCount(in: result.text), idealRange: range, language: script.paceLanguage) {
                message += " · " + length
            }
            sayResult(message, kind: .cue, ending: work, about: title, away: Self.versionSaved(platform.label, of: title))
        } catch {
            sayFailure(error, ending: work, about: title) { await $0.makeVersion(for: platform) }
        }
    }

    private func doneMessage(for tool: ScriptTool) -> String {
        switch tool {
        case .fitToTime:
            let range = DurationText.range(preset.idealRange)
            return String(localized: "Fitted to \(range)")
        case .inMyVoice:
            let sounds = profile.profile.sounds.prefix(2).map { $0.label.lowercased() }.joined(separator: ", ")
            return String(localized: "In your voice · \(sounds)")
        case .moreEnergy: return String(localized: "More energy")
        case .fixGrammar: return String(localized: "Grammar fixed")
        case .strongerCTA: return String(localized: "Stronger call to action")
        case .moreHuman: return String(localized: "More natural")
        case .lessDefensive: return String(localized: "Removed defensive lines")
        case .shorterAndDirect: return String(localized: "Shorter")
        case .newHooks, .addDisclosure, .translate: return String(localized: "Done")
        }
    }

    // MARK: - Library actions

    func duplicate() {
        library.duplicate([scriptID])
        // Not written (a full iPhone): the app says so (`RootView`), never that it was saved.
        guard !library.saveFailed else { return }
        toast.show(String(localized: "Duplicated"))
    }

    func move(to folder: String?) {
        library.move([scriptID], toFolder: folder)
        toast.show(folder.map { String(localized: "Moved to “\($0)”") } ?? String(localized: "Removed from folder"))
    }

    func startNewFolder() {
        newFolderName = ""
        isNamingFolder = true
    }

    func confirmNewFolder() {
        guard let name = library.createFolder(named: newFolderName) else {
            if !newFolderName.trimmingCharacters(in: .whitespaces).isEmpty {
                toast.show(String(localized: "That folder already exists"), kind: .problem)
            }
            return
        }
        move(to: name)
    }

    /// Deletes, with Undo for 4 s as the list does: a script is a lot of words to lose to one tap next to "Share".
    func delete() {
        guard let script else { return }
        library.delete([scriptID])
        toast.show(String(localized: "Script deleted"), action: ToastAction(title: String(localized: "Undo")) { [library] in library.restore([script]) })
    }
}
