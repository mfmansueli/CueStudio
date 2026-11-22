//
//  TakeLibraryEncoder.swift
//  Cue Studio
//

import Foundation
import Synchronization

/// `takes.json` encoded a take at a time, each take's JSON kept from the save before while the take is the same, so a change
/// re-encodes the takes it touched and not the whole library (every take carries its script and its edit, captions and all, and
/// the library is saved on the main thread after each change: marking a take best, Done in the editor). The file is the one
/// `JSONEncoder.library` writes for the whole list, byte for byte. A take's equality covers everything it encodes.
nonisolated final class TakeLibraryEncoder: Sendable {
    private struct Piece {
        let take: Take
        let data: Data
    }

    private let pieces = Mutex<[UUID: Piece]>([:])
    private let reencoded = Mutex(0)

    /// How many takes the last `encode` encoded (the others came from the save before).
    var takesEncodedLast: Int { reencoded.withLock { $0 } }

    func encode(_ takes: [Take]) throws -> Data {
        try pieces.withLock { pieces in
            let encoder = JSONEncoder.library
            var kept: [UUID: Piece] = [:]
            kept.reserveCapacity(takes.count)
            var parts: [Data] = []
            parts.reserveCapacity(takes.count)
            var encoded = 0
            for take in takes {
                let data: Data
                if let known = pieces[take.id], known.take == take {
                    data = known.data
                } else {
                    data = try encoder.encode(take)
                    encoded += 1
                }
                kept[take.id] = Piece(take: take, data: data)
                parts.append(data)
            }
            var file = Data()
            file.reserveCapacity(parts.reduce(2 + max(0, parts.count - 1)) { $0 + $1.count })
            file.append(UInt8(ascii: "["))
            for (index, part) in parts.enumerated() {
                if index > 0 { file.append(UInt8(ascii: ",")) }
                file.append(part)
            }
            file.append(UInt8(ascii: "]"))
            pieces = kept
            reencoded.withLock { $0 = encoded }
            return file
        }
    }
}
