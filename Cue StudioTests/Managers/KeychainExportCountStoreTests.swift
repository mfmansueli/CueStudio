//
//  KeychainExportCountStoreTests.swift
//  Cue StudioTests
//

import Foundation
import Security
import Testing
@testable import Cue_Studio

/// The free exports used, kept in the Keychain (`KeychainExportCountStore`): what makes "reinstalling doesn't give them back"
/// true. Each test has a service of its own and deletes its item, so the app's own count is never touched. (Before the first
/// unlock the Keychain can't be read, which the Simulator can't do: `UsageQuotaServiceTests` covers it with a fake.)
@MainActor
@Suite("Export count in the Keychain")
struct KeychainExportCountStoreTests {
    private let service = "studio.cue.usage.test-\(UUID().uuidString)"

    private func removeItem() {
        _ = SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
    }

    /// An item written the way the store writes it, with any value: what a broken or older count looks like.
    private func write(_ value: String) {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "freeExportsUsed",
            kSecValueData as String: Data(value.utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
    }

    @Test func nothingSavedIsNoneUsed() {
        removeItem()
        defer { removeItem() }
        #expect(KeychainExportCountStore(service: service).load() == 0)
    }

    /// The first save adds the item, the next one replaces it, and a new store (Cue opened again) reads the last.
    @Test func aSavedCountIsReadBackAndTheNextSaveReplacesIt() {
        removeItem()
        defer { removeItem() }
        let store = KeychainExportCountStore(service: service)
        store.save(2)
        #expect(store.load() == 2)
        store.save(3)
        #expect(store.load() == 3)
        #expect(KeychainExportCountStore(service: service).load() == 3)
    }

    /// A value that isn't a count reads as none used, and never as a negative number of exports.
    @Test(arguments: ["not a number", "-4"])
    func aValueThatIsNotACountIsNoneUsed(_ value: String) {
        removeItem()
        defer { removeItem() }
        write(value)
        #expect(KeychainExportCountStore(service: service).load() == 0)
    }
}
