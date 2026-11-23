//
//  DataEraserServiceTests.swift
//  Cue StudioTests
//

import Foundation
import Testing
@testable import Cue_Studio

@MainActor
@Suite("Delete my Cue data")
struct DataEraserServiceTests {
    /// What Cue left in the temporary folder under its own name goes with everything else (exported videos waiting there, of takes
    /// deleted before too, and covers); nothing else there is Cue's to remove.
    @Test func cuesOwnTemporaryFilesGoAndNothingElse() throws {
        let folder = URL.temporaryDirectory.appending(path: "erase-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["Cue-1a2b3c4d.mov", "Cue-cover-1a2b3c4d.jpg", "Cue-speech-9.caf", "other-app.mov"] {
            try Data("x".utf8).write(to: folder.appending(path: name))
        }
        DataEraserService.removeTemporaryFiles(in: folder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) == ["other-app.mov"])
    }

    @Test func everythingTheCreatorMadeGoesAndTheExportCounterStays() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let script = TestData.script()
        let library = ScriptLibraryService(repository: FakeScriptRepository(scripts: [script]))
        library.load()
        let take = TestData.take(scriptID: script.id)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let profile = CreatorProfileService(defaults: defaults.defaults)
        profile.saveVoiceSetup(role: .entertainer, niches: [.food], vocabulary: .simple, sounds: [.casual])
        // What the creator imported and what Cue learned from their approvals is theirs to erase too.
        let imported = WritingAnalyzer.analyze(WritingSamples.maya.map { WritingPiece(text: $0) })
        profile.apply(WritingImportProposalBuilder.build(analysis: imported, reading: nil, profile: profile.profile))
        profile.recordApproval(of: "Okay, real talk. " + String(repeating: "Mornings are hard for everybody and that is fine. ", count: 6))
        #expect(!profile.profile.excerpts.isEmpty && profile.profile.fingerprint != nil && !profile.profile.approvedSamples.isEmpty)
        profile.setOneIdea(true)
        let preferences = PreferencesService(defaults: defaults.defaults)
        preferences.customCues = ["laugh"]
        let quota = UsageQuotaService(counter: FakeExportCountStore(count: 1), defaults: defaults.defaults)
        let brands = BrandStore(repository: InMemoryBrandRepository())
        _ = brands.save(BrandBrief(name: "Acme", product: "Soap"))
        defaults.defaults.set(Data("stars".utf8), forKey: DefaultsKey.skyMemory)
        let myWords = MyWordsStore(defaults: defaults.defaults)
        myWords.words = MyWordsList(["TikTok"])
        let eraser = DataEraserService(
            library: library, takes: takes, drafts: FakeDraftStore(), logbook: LogbookService(defaults: defaults.defaults), brands: brands,
            profile: profile, preferences: preferences, defaults: defaults.defaults, eraseLooseFiles: {}
        )

        eraser.eraseEverything()

        #expect(library.scripts.isEmpty)
        #expect(takes.takes.isEmpty)
        #expect(brands.brands.isEmpty)
        #expect(defaults.defaults.object(forKey: DefaultsKey.skyMemory) == nil, "the stars earlier versions kept")
        #expect(myWords.words.isEmpty, "My words")
        #expect(profile.profile == CreatorProfile())
        #expect(profile.profile.excerpts.isEmpty && profile.profile.fingerprint == nil && profile.profile.approvedSamples.isEmpty)
        #expect(!profile.profile.style.oneIdea)
        #expect(preferences.customCues.isEmpty)
        #expect(PreferencesService(defaults: defaults.defaults).customCues.isEmpty)
        // The export used is still used: deleting data can't hand back free exports.
        #expect(quota.exportsLeft(for: .free) == 2)
    }

    @Test func theVoiceTipsStartOverAndTheirOldHistoryIsNeverWrittenBack() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let profile = CreatorProfileService(defaults: defaults.defaults)
        let scheduler = VoiceQuestionScheduler(profile: profile, defaults: defaults.defaults)
        scheduler.registerAppOpen()
        scheduler.skipped(.openings)
        let eraser = DataEraserService(
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), takes: TakeLibraryService(repository: FakeTakeRepository()),
            drafts: FakeDraftStore(), logbook: LogbookService(defaults: defaults.defaults), brands: BrandStore(repository: InMemoryBrandRepository()),
            profile: profile, preferences: PreferencesService(defaults: defaults.defaults),
            defaults: defaults.defaults, voiceQuestions: scheduler, eraseLooseFiles: {}
        )

        eraser.eraseEverything()

        #expect(scheduler.state == VoiceQuestionState())
        // The scheduler's next save (any tip event) keeps only what happened after the erase.
        scheduler.skipped(.endings)
        let relaunched = VoiceQuestionScheduler(profile: profile, defaults: defaults.defaults)
        #expect(relaunched.state.skipped == [VoiceQuestion.endings.rawValue])
        #expect(relaunched.state.firstEligibleDays.isEmpty)
    }

    /// What is on disk goes too, not only what the screens show: a fresh read finds nothing, and nothing made from the creator's
    /// work is left behind (folders, the ideas written for them, the share queue, exported videos, a damaged library's copies).
    @Test func nothingTheCreatorMadeIsLeftOnDisk() throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let folder = URL.temporaryDirectory.appending(path: "erase-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scriptFolder = folder.appending(path: "Library", directoryHint: .isDirectory)
        let takeFolder = folder.appending(path: "Takes", directoryHint: .isDirectory)
        let exportFolder = folder.appending(path: "Exports", directoryHint: .isDirectory)
        for directory in [scriptFolder, takeFolder, exportFolder] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let script = TestData.script(folder: "Ideas")
        try LocalScriptRepository(directory: scriptFolder).save(ScriptLibrarySnapshot(scripts: [script], folders: ["Ideas"]))
        try Data("old library".utf8).write(to: scriptFolder.appending(path: "scripts-kept-2026.json"))
        try Data("old takes".utf8).write(to: takeFolder.appending(path: "takes-kept-2026.json"))
        let library = ScriptLibraryService(repository: LocalScriptRepository(directory: scriptFolder))
        library.load()
        let take = TestData.take(scriptID: script.id)
        let takes = TakeLibraryService(repository: FakeTakeRepository(takes: [take]))
        takes.load()
        let quota = UsageQuotaService(counter: FakeExportCountStore(count: 1), defaults: defaults.defaults)
        let ledger = ExportLedgerService(store: FakeExportLedgerStore(), quota: quota, directory: exportFolder)
        let exported = exportFolder.appending(path: "export.mp4")
        try Data([1]).write(to: exported)
        _ = ledger.begin(takeID: take.id, fingerprint: "f", file: exported)
        let shareQueue = ShareQueueService(defaults: defaults.defaults)
        _ = shareQueue.begin(takeID: take.id, operationID: UUID(), title: script.title, networks: [.tiktok])
        defaults.defaults.set(Data("ideas".utf8), forKey: DefaultsKey.ideaSuggestions)
        // Each topic's ingredients are kept under what the creator said they are and aim for (QA hunt 23/11/2026: they stayed).
        defaults.defaults.set(Data("ingredients".utf8), forKey: DefaultsKey.ideaIngredients)
        defaults.defaults.set(Data("cover".utf8), forKey: DefaultsKey.myCoverStudioStyle)
        let profile = CreatorProfileService(defaults: defaults.defaults)
        let ideas = IdeaSuggestionService(writer: FakeScriptWriter(), profile: profile, interfaceLanguage: { .english }, defaults: defaults.defaults)
        let eraser = DataEraserService(
            library: library, takes: takes, drafts: FakeDraftStore(), logbook: LogbookService(defaults: defaults.defaults),
            brands: BrandStore(repository: InMemoryBrandRepository()), profile: profile,
            preferences: PreferencesService(defaults: defaults.defaults), defaults: defaults.defaults, ledger: ledger, shareQueue: shareQueue,
            ideas: ideas, eraseLooseFiles: {}
        )

        eraser.eraseEverything()

        let reread = try LocalScriptRepository(directory: scriptFolder).load()
        #expect(reread.scripts.isEmpty)
        #expect(reread.folders.isEmpty, "the folders go with the scripts")
        #expect(library.folders.isEmpty)
        let left = try FileManager.default.contentsOfDirectory(atPath: scriptFolder.path(percentEncoded: false))
        #expect(left == ["scripts.json"], "a damaged library's copy holds scripts too")
        #expect(!FileManager.default.fileExists(atPath: exported.path(percentEncoded: false)), "the exported video waiting to be shared")
        #expect(shareQueue.queues.isEmpty)
        #expect(ShareQueueService(defaults: defaults.defaults).queues.isEmpty)
        #expect(defaults.defaults.object(forKey: DefaultsKey.ideaSuggestions) == nil)
        #expect(defaults.defaults.object(forKey: DefaultsKey.ideaIngredients) == nil, "the ideas' ingredients, keyed by who the creator is")
        #expect(defaults.defaults.object(forKey: DefaultsKey.myCoverStudioStyle) == nil)
        // The ledger keeps its ids so deleting data can't hand back free exports.
        #expect(quota.exportsLeft(for: .free) == 2)
    }

    /// What no take names any more goes too: a video and a draft left by a take deleted before, an editor file a failed import
    /// left, a damaged library's copy and a recording the camera left for `TakeRecovery`, which would come back as a take.
    @Test func whatNoTakeNamesAnyMoreGoesToo() throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let folder = URL.temporaryDirectory.appending(path: "erase-loose-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let takeFolder = folder.appending(path: "Takes", directoryHint: .isDirectory)
        let mediaFolder = folder.appending(path: "EditMedia", directoryHint: .isDirectory)
        let cameraFolder = folder.appending(path: "tmp", directoryHint: .isDirectory)
        for directory in [takeFolder, mediaFolder, cameraFolder] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let take = TestData.take(scriptID: nil)
        try LocalTakeRepository(directory: takeFolder).saveTakes([take])
        for name in [take.fileName, "earlier-take.mov", "earlier-take.mov.cuemotion", "takes-kept-2026.json"] {
            try Data([1]).write(to: takeFolder.appending(path: name))
        }
        try Data([1]).write(to: mediaFolder.appending(path: "failed-import.mov"))
        let leftover = cameraFolder.appending(path: "\(TakeRecovery.prefix)\(UUID().uuidString).mov")
        let notARecording = cameraFolder.appending(path: "other.mov")
        for file in [leftover, notARecording] { try Data([1]).write(to: file) }
        let takes = TakeLibraryService(repository: LocalTakeRepository(directory: takeFolder))
        takes.load()
        let drafts = FakeDraftStore()
        let orphan = UUID()
        drafts.drafts[orphan] = QuickEditDraft(
            takeID: orphan, edit: TakeEdit(sourceDuration: 10, aspect: .vertical), playhead: 0, history: EditHistory(), savedAt: TestData.now
        )
        let eraser = DataEraserService(
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), takes: takes, drafts: drafts,
            logbook: LogbookService(defaults: defaults.defaults), brands: BrandStore(repository: InMemoryBrandRepository()),
            profile: CreatorProfileService(defaults: defaults.defaults), preferences: PreferencesService(defaults: defaults.defaults),
            defaults: defaults.defaults,
            eraseLooseFiles: {
                EditMediaFiles.removeAll(in: mediaFolder)
                TakeRecovery.removeLeftovers(folder: cameraFolder)
            }
        )

        eraser.eraseEverything()

        #expect(!FileManager.default.fileExists(atPath: takeFolder.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: mediaFolder.path(percentEncoded: false)))
        #expect(drafts.drafts.isEmpty)
        let camera = try FileManager.default.contentsOfDirectory(atPath: cameraFolder.path(percentEncoded: false))
        #expect(camera == ["other.mov"], "only the camera's own recordings")
        // An empty library starts and is saved again.
        #expect(try LocalTakeRepository(directory: takeFolder).loadTakes().isEmpty)
        let recording = folder.appending(path: "new.mov")
        try Data([1]).write(to: recording)
        try takes.addTake(fileAt: recording, duration: 5, script: nil, camera: CameraSettings())
        #expect(try LocalTakeRepository(directory: takeFolder).loadTakes().count == 1)
    }

    /// Ultra AI's permission is taken back with the rest (owner, 09/11/2026): the next Ultra AI script asks again, and the dock's writer is
    /// Apple Intelligence until then. What Sign in with Apple left and what waits to be sent to the telemetry go too; the two switches of
    /// Privacy & AI data stay as the creator set them.
    @Test func ultraAsksAgainAndNothingOfTheLoginOrTheReportsIsLeft() {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let consent = UltraConsentService(defaults: defaults.defaults, now: { TestData.now })
        consent.grant()
        let ultra = UltraScriptService(client: FakeUltraModelClient(), consent: consent, budget: UltraCallBudget(defaults: defaults.defaults))
        #expect(ultra.isReady)
        let ideaDraft = IdeaDraftService(defaults: defaults.defaults)
        ideaDraft.engine = .ultra
        defaults.defaults.set(Data("account".utf8), forKey: DefaultsKey.legacyAppleAccount)
        let telemetry = FakeTelemetry()
        let privacy = PrivacyPreferencesService(defaults: defaults.defaults, writer: FakeScriptWriter(), telemetry: telemetry)
        privacy.helpsImproveCue = true
        let eraser = DataEraserService(
            library: ScriptLibraryService(repository: FakeScriptRepository(scripts: [])), takes: TakeLibraryService(repository: FakeTakeRepository()),
            drafts: FakeDraftStore(), logbook: LogbookService(defaults: defaults.defaults), brands: BrandStore(repository: InMemoryBrandRepository()),
            profile: CreatorProfileService(defaults: defaults.defaults), preferences: PreferencesService(defaults: defaults.defaults),
            defaults: defaults.defaults, ideaDraft: ideaDraft, ultraConsent: consent, telemetry: telemetry, eraseLooseFiles: {}
        )

        eraser.eraseEverything()

        #expect(!ultra.isReady, "Ultra AI writes nothing more until the creator allows it again")
        #expect(!UltraConsentService(defaults: defaults.defaults).isGranted, "the next launch asks too")
        #expect(UltraScriptService(
            client: FakeUltraModelClient(), consent: UltraConsentService(defaults: defaults.defaults), budget: UltraCallBudget(defaults: defaults.defaults)
        ).isReady == false)
        #expect(ideaDraft.engine == .apple)
        #expect(defaults.defaults.object(forKey: DefaultsKey.legacyAppleAccount) == nil)
        #expect(telemetry.discards == 1)
        #expect(telemetry.isCollecting == true, "the switch is the creator's, not their data")
        #expect(PrivacyPreferencesService(defaults: defaults.defaults, writer: FakeScriptWriter(), telemetry: FakeTelemetry()).helpsImproveCue)
    }
}
