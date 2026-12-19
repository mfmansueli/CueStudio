//
//  RealPartsSeed.swift
//  Cue Studio
//

#if DEBUG
import Foundation

/// `-uiTestRealParts <take> "<file>@<words it starts at>|<words it stopped before>@<seconds>;…"`: a video in parts made of copies (hard
/// links) of the creator's own recordings, in memory, standing in for a recording the creator didn't make: each one a take of `take`'s
/// script (a file name in Takes), read from the words where it starts (empty: the top) to the ones it stopped before (empty: the end), as Voice Following notes
/// it (`TakeReading`), a minute after the one before. A file is a name in Takes, or
/// `Documents/<name>` for a cut of one made on the Mac and copied in. The recordings themselves are never changed
/// (`RealPartsDeviceUITests`, the owner's video 7).
enum RealPartsSeed {
    static func add(asked arguments: [String], to takes: inout [Take], repository: InMemoryTakeRepository) {
        guard let flag = arguments.firstIndex(of: "-uiTestRealParts"), arguments.indices.contains(flag + 2) else { return }
        let folder = URL.applicationSupportDirectory.appending(path: "Takes", directoryHint: .isDirectory)
        let specs = arguments[flag + 2].split(separator: ";").map { $0.split(separator: "@").map(String.init) }
        let records = (try? Data(contentsOf: folder.appending(path: "takes.json")))
            .flatMap { try? JSONDecoder.library.decode(LossyList<Take>.self, from: $0) }?.elements ?? []
        guard let record = records.first(where: { $0.fileName == arguments[flag + 1] }),
              let script = record.scriptReference else { return }
        let words = ScriptWords(text: script.text, language: script.language)
        // The word where `phrase` starts; the end when it is empty or not in the script.
        func word(_ phrase: Substring) -> Int {
            let wanted = ScriptWords.tokens(in: String(phrase), language: script.language)
            guard !wanted.isEmpty else { return words.count }
            return words.tokens.indices.first { words.tokens[$0...].starts(with: wanted) } ?? words.count
        }
        let video = UUID()
        let start = Date.now.addingTimeInterval(-3600)
        for (index, spec) in specs.enumerated() where spec.count == 3 {
            let bounds = spec[1].split(separator: "|", omittingEmptySubsequences: false)
            guard bounds.count == 2, let seconds = TimeInterval(spec[2]) else { continue }
            let from = bounds[0].isEmpty ? 0 : word(bounds[0])
            let documents = "Documents/"
            let original = spec[0].hasPrefix(documents)
                ? URL.documentsDirectory.appending(path: String(spec[0].dropFirst(documents.count)))
                : folder.appending(path: spec[0])
            var take = record
            take.id = UUID()
            take.number = index + 1
            take.fileName = "real-part-\(index + 1)-" + original.lastPathComponent
            take.duration = seconds
            take.recordedAt = start.addingTimeInterval(Double(index) * 60)
            take.isBest = false
            take.bestMarkedAt = nil
            take.edit = nil
            take.isEdited = false
            take.isExported = false
            take.reading = TakeReading(start: words.place(ofWord: from), end: words.place(ofWord: word(bounds[1])), followedVoice: true)
            take.part = TakePart(video: video)
            let copy = repository.videoURL(named: take.fileName)
            try? FileManager.default.removeItem(at: copy)
            if (try? FileManager.default.linkItem(at: original, to: copy)) == nil { try? FileManager.default.copyItem(at: original, to: copy) }
            takes.append(take)
        }
        try? repository.saveTakes(takes)
    }
}
#endif
