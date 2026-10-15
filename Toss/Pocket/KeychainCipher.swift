import CryptoKit
import Foundation
import Security
import TossCore

/// ポケットの封。鍵は Keychain に 1 つ（この Mac だけ、初回ロック解除後に使える）。本文は ChaChaPoly。
/// 投げた文に秘密が混ざっても、保存ファイルを開いただけでは読めない。
struct KeychainCipher: PocketCipher {
    private let key: SymmetricKey

    static let service = "com.iam74k4.Toss"
    static let account = "pocket-key"

    /// Keychain から鍵を読む。なければ作って入れる。Keychain が使えなければ nil（呼ぶ側は平文で退避）。
    static func load() -> KeychainCipher? {
        if let data = read() { return KeychainCipher(key: SymmetricKey(data: data)) }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        guard store(data) else { return nil }
        return KeychainCipher(key: key)
    }

    func seal(_ plaintext: Data) throws -> Data {
        try ChaChaPoly.seal(plaintext, using: key).combined
    }

    func open(_ sealed: Data) throws -> Data {
        try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: sealed), using: key)
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func read() -> Data? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func store(_ data: Data) -> Bool {
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecDuplicateItem
    }
}
