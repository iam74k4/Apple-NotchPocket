import Foundation

/// 鍵の検証に使う公開鍵（Ed25519、raw 32 bytes）。tools/license/toss-license.swift gen が作った対の片方。
/// 秘密鍵はリポジトリに入れない（~/.config/toss/license-signing.key）。
enum LicensePublicKey {
    static let base64 = "fH3QAxvoSn+e6S8XTidK1+s22EUPgWBc9C7VMxmeOt4="
    static var data: Data { Data(base64Encoded: base64)! }
}
