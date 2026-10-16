import CryptoKit
import Foundation
import Security
import TossCore

/// ポケットの封。鍵は Keychain に 1 つ（この Mac だけ、初回ロック解除後に使える）。本文は ChaChaPoly。
/// 投げた文に秘密が混ざっても、保存ファイルを開いただけでは読めない。
struct KeychainCipher: PocketCipher {
    private let key: SymmetricKey

    /// 本番の Bundle ID では従来と同じ項目。サンドボックスの試しのビルドは別の項目を使い、本番の鍵に触らない。
    static let service = Bundle.main.bundleIdentifier ?? "com.iam74k4.NotchPocket"
    /// 旧名（Toss）のときの鍵。新しい名前の側に鍵が無ければ、ここから写す
    static let legacyService = "com.iam74k4.Toss"
    static let account = "pocket-key"

    /// Keychain から鍵を読む。まだ無いときだけ作って入れる。
    /// 読めない（鍵束が閉じている、許可を断られた）ときに新しい鍵を作ると、前のポケットが開けなくなるので作らない。nil を返す。
    static func load() -> KeychainCipher? {
        switch read() {
        case .found(let data):
            return KeychainCipher(key: SymmetricKey(data: data))
        case .notFound:
            // 旧名（Toss）のときの鍵があれば写して使う。無ければ新しく作る
            if case .found(let legacy) = read(service: legacyService) {
                _ = store(legacy)
                return KeychainCipher(key: SymmetricKey(data: legacy))
            }
            let key = SymmetricKey(size: .bits256)
            let data = key.withUnsafeBytes { Data($0) }
            switch store(data) {
            case errSecSuccess:
                return KeychainCipher(key: key)
            case errSecDuplicateItem:
                // ほかの起動が先に入れた。そちらを使う
                if case .found(let existing) = read() { return KeychainCipher(key: SymmetricKey(data: existing)) }
                return nil
            default:
                return nil
            }
        case .failed:
            return nil
        }
    }

    enum ReadResult { case found(Data), notFound, failed(OSStatus) }

    func seal(_ plaintext: Data) throws -> Data {
        try ChaChaPoly.seal(plaintext, using: key).combined
    }

    func open(_ sealed: Data) throws -> Data {
        try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: sealed), using: key)
    }

    private static func query(service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static var baseQuery: [String: Any] { query(service: service) }

    private static func read(service: String = KeychainCipher.service) -> ReadResult {
        var query = query(service: service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, data.count == 32 else { return .failed(errSecDecode) }
            return .found(data)
        case errSecItemNotFound:
            return .notFound
        default:
            return .failed(status)
        }
    }

    private static func store(_ data: Data) -> OSStatus {
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil)
    }
}
