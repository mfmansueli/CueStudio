//
//  SampleTakesLibrary.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// `-uiTestTakesLibrary`, with `-uiTestInMemory`: a creator's busy Takes, in place of the sample takes. Twelve videos ready to post, five with an
/// edit open, two in parts to put together, three to pick, and one waiting over a month; and the finished ones, each gone out another way:
/// recorded weeks ago and posted today on TikTok, on three networks, only saved to Photos (twice), and shared before Cue kept how. Titles as a
/// creator from Brazil writes them. No video files. Never shipped.
struct SampleTakesLibrary {
    private(set) var takes: [Take] = []
    private(set) var operations: [ExportOperation] = []
    private(set) var records: [ShareRecord] = []
    private var edited: [Take] = []
    private let now: Date

    init?(arguments: [String], now: Date = .now) {
        guard arguments.contains("-uiTestTakesLibrary") else { return nil }
        self.now = now
        addToFinish()
        addFinished()
    }

    func seed(_ drafts: InMemoryQuickEditDraftStore) {
        for take in edited {
            var edit = TakeEdit(sourceDuration: take.duration, aspect: take.aspect)
            edit.filter = .warm
            drafts.save(QuickEditDraft(takeID: take.id, edit: edit, playhead: 0, history: EditHistory(), savedAt: take.recordedAt))
        }
    }

    /// Confirmed posts, read by `MilestoneService`.
    func seed(_ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(records), forKey: DefaultsKey.shareRecords)
    }

    private mutating func addToFinish() {
        let ready = [
            "3 hábitos que mudaram minhas manhãs", "Café coado em casa, do jeito certo", "O que levo na mala de mão", "Treino de 10 minutos sem peso",
            "Minha rotina de skincare", "Arrumando a mesa do zero", "Unboxing da luminária Lumen", "Um dia comigo em Lisboa",
            "Como eu organizo a semana", "Receita de panqueca de aveia", "Livros que li em novembro", "Perguntas que vocês mandaram",
        ]
        let networks: [Platform] = [.tiktok, .reels, .shorts]
        for (index, title) in ready.enumerated() { add(title, networks[index % 3], daysAgo: 0.3 + Double(index) * 1.7) }
        let editing = ["Tour pela cozinha nova", "Erros que cometi gravando", "Bastidores do ensaio", "Feira de domingo", "Dica rápida de luz"]
        for (index, title) in editing.enumerated() {
            add(title, networks[index % 3], daysAgo: 0.5 + Double(index) * 2)
            if let take = takes.last { edited.append(take) }
        }
        addInParts(SampleScripts.morningHabits, title: "Por que larguei o celular de manhã", daysAgo: 0.8)
        addInParts(SampleScripts.lampReview, title: "Luminária Lumen, duas semanas depois", daysAgo: 4)
        for (index, title) in ["Meu setup de gravação", "Viagem barata no inverno", "Respondendo comentários"].enumerated() {
            add(title, networks[index], daysAgo: 1 + Double(index) * 3, takes: 3 - index % 2)
        }
        add("Plantas que não morrem", .tiktok, daysAgo: 48)
    }

    private mutating func addFinished() {
        add("O vídeo de novembro", .tiktok, daysAgo: 35)
        finish([.photoLibrary(assetID: "a")], daysAgo: 35, postedOn: [.tiktok])
        add("Dia de mercado", .reels, daysAgo: 2)
        finish([.photoLibrary(assetID: "b")], daysAgo: 0.02)
        add("Três redes, um vídeo só", .shorts, daysAgo: 3)
        finish([.tikTokShareKit], daysAgo: 1, postedOn: [.tiktok, .reels, .shorts], postedDaysAgo: 1)
        add("Cortes do podcast", .tiktok, daysAgo: 6)
        finish([.activity(type: "com.apple.UIKit.activity.AirDrop")], daysAgo: 5)
        add("O primeiro de todos", .reels, daysAgo: 70)
        if let last = takes.indices.last { takes[last].isExported = true }
    }

    private mutating func add(_ title: String, _ platform: Platform, daysAgo: Double, takes count: Int = 1) {
        let script = UUID()
        for number in 1...count {
            let date = now.addingTimeInterval(-daysAgo * 86_400 + Double(number) * 300)
            takes.append(take(title, script: script, platform: platform, number: number, seconds: 24 + Double(takes.count * 7 % 50), at: date))
        }
    }

    /// A script read in two takes, its first half and the rest, never put together.
    private mutating func addInParts(_ script: Script, title: String, daysAgo: Double) {
        let words = ScriptWords(text: script.text, language: script.language)
        let middle = words.place(ofWord: words.count / 2)
        for number in 1...2 {
            let date = now.addingTimeInterval(-daysAgo * 86_400 + Double(number) * 300)
            var part = take(title, script: script.id, platform: script.platform, number: number, seconds: 28, at: date)
            part.scriptVersion = script.version
            part.scriptReference = script
            part.reading = TakeReading(
                start: number == 1 ? .top : middle, end: number == 1 ? middle : words.place(ofWord: words.count), followedVoice: true
            )
            part.part = TakePart(video: TakeVideoKey.firstVideo(of: script.id, platform: script.platform))
            takes.append(part)
        }
    }

    /// The last take added went out this way, that long ago, and was confirmed live on `networks`.
    private mutating func finish(_ deliveries: [DeliveryEvidence], daysAgo: Double, postedOn networks: [Platform] = [], postedDaysAgo: Double = 0.01) {
        guard let last = takes.indices.last else { return }
        takes[last].isExported = true
        let date = now.addingTimeInterval(-daysAgo * 86_400)
        operations.append(ExportOperation(
            id: UUID(), takeID: takes[last].id, fingerprint: takes[last].id.uuidString, fileName: "gone.mov", createdAt: date, countedAt: date,
            deliveries: deliveries
        ))
        guard !networks.isEmpty else { return }
        records.append(ShareRecord(
            takeID: takes[last].id, date: now.addingTimeInterval(-postedDaysAgo * 86_400), platforms: networks, topic: nil
        ))
    }

    private func take(_ title: String, script: UUID, platform: Platform, number: Int, seconds: TimeInterval, at date: Date) -> Take {
        Take(
            scriptID: script, scriptTitle: title, scriptVersion: 1, number: number, duration: seconds, recordedAt: date,
            fileName: "library-\(script.uuidString.prefix(6))-\(number).mov", resolution: .hd1080, frameRate: .fps30, aspect: .portrait, platform: platform
        )
    }
}
#endif
