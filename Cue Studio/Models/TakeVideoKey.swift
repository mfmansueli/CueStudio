//
//  TakeVideoKey.swift
//  Cue Studio
//

import Foundation

/// Which video a take belongs to: a script's takes recorded for one network (`Take.platform`, the owner, 09/11/2026), and among them one
/// video (`TakePart.video`, 17/12/2026), so "New video" of the same script and network is a video of its own. A take without a script
/// (freestyle, imported) is a video alone. Every place that groups takes into videos asks this, never the script alone: Takes and its network
/// chips, the review's strip ("TAKE 2 OF 3"), its stage and ★, Pick best, the notifications' facts, the first star, the first voyage and the
/// recorder's last take. Where a video was posted (`ShareRecord.platforms`) never changes it.
nonisolated enum TakeVideoKey: Hashable, Sendable {
    /// A script's video for one network (nil: a take from before every take kept its network, `TakePlatformMigration`).
    case script(UUID, Platform?, video: UUID)
    /// A freestyle or imported take: alone.
    case alone(UUID)

    init(_ take: Take) {
        if let scriptID = take.scriptID {
            self = .script(scriptID, take.platform, video: take.part?.video ?? Self.firstVideo(of: scriptID, platform: take.platform))
        } else {
            self = .alone(take.id)
        }
    }

    /// The video a script's takes for one network had before takes noted theirs (1.0.2 and before), which the takes that go on with it join:
    /// the same on every launch and every iPhone, so nothing recorded before moves to another video. Only "New video" starts another.
    static func firstVideo(of scriptID: UUID, platform: Platform?) -> UUID {
        guard let platform else { return scriptID }
        var bytes = withUnsafeBytes(of: scriptID.uuid) { Array($0) }
        // FNV-1a of the network's name: Swift's own hash changes from launch to launch.
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in platform.rawValue.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        for index in 0..<8 { bytes[8 + index] ^= UInt8(truncatingIfNeeded: hash >> (8 * index)) }
        return bytes.withUnsafeBytes { UUID(uuid: $0.load(as: uuid_t.self)) }
    }

    /// The video a script's next take for `platform` joins: the one its newest take is in, else its first.
    static func current(ofScript scriptID: UUID, platform: Platform?, in takes: [Take]) -> TakeVideoKey {
        takes.filter { $0.scriptID == scriptID && $0.platform == platform }.max { $0.recordedAt < $1.recordedAt }?.videoKey
            ?? .script(scriptID, platform, video: firstVideo(of: scriptID, platform: platform))
    }

    /// The video's id (`TakePart.video`); nil for a take alone.
    var video: UUID? {
        switch self {
        case .script(_, _, let video): video
        case .alone: nil
        }
    }

    /// The video's id in Takes: a script's first video keeps the one it always had, the script's id with the network after it
    /// ("<script>.reels"); another video, its own id; a take alone, its own id.
    var id: String {
        switch self {
        case .script(let scriptID, let platform, let video) where video != Self.firstVideo(of: scriptID, platform: platform):
            video.uuidString
        case .script(let scriptID, let platform, _):
            platform.map { "\(scriptID.uuidString).\($0.rawValue)" } ?? scriptID.uuidString
        case .alone(let takeID): takeID.uuidString
        }
    }

    /// The takes of `takes` in this video, in their order.
    func takes(in takes: [Take]) -> [Take] {
        takes.filter { TakeVideoKey($0) == self }
    }

    /// Videos among `takes`: how many keys they have.
    static func count(in takes: [Take]) -> Int {
        Set(takes.map(TakeVideoKey.init)).count
    }
}
