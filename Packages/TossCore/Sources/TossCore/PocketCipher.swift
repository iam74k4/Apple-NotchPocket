import Foundation

/// ポケットの保存を暗号化する人。鍵の置き場所はアプリ側（Keychain）。コアは中身を知らない。
public protocol PocketCipher: Sendable {
    func seal(_ plaintext: Data) throws -> Data
    func open(_ sealed: Data) throws -> Data
}

/// 暗号化しない（テストと、鍵が用意できなかったときの退避）。
public struct PlainCipher: PocketCipher {
    public init() {}
    public func seal(_ plaintext: Data) throws -> Data { plaintext }
    public func open(_ sealed: Data) throws -> Data { sealed }
}
