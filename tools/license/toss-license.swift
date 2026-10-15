#!/usr/bin/env swift
// ライセンス鍵の発行。インターネットには何も送らない設計なので、鍵は署名で確かめる。
//
//   swift tools/license/toss-license.swift gen            署名鍵を作る（~/.config/toss/license-signing.key。公開鍵を表示）
//   swift tools/license/toss-license.swift sign "名前"     鍵の文字列を 1 本発行する（買った人に渡す）
//   swift tools/license/toss-license.swift verify <鍵>     手元で検証する
//
// 公開鍵は Toss/App/LicensePublicKey.swift に埋める。秘密鍵はリポジトリに入れない。
import CryptoKit
import Foundation

let keyURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/toss/license-signing.key")
let args = CommandLine.arguments.dropFirst()

func base64url(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}
func base64urlDecode(_ s: String) -> Data? {
    var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while b.count % 4 != 0 { b += "=" }
    return Data(base64Encoded: b)
}
func loadKey() -> Curve25519.Signing.PrivateKey {
    guard let raw = try? Data(contentsOf: keyURL), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        print("署名鍵がありません。先に gen を実行してください: \(keyURL.path)"); exit(1)
    }
    return key
}

switch args.first {
case "gen":
    if FileManager.default.fileExists(atPath: keyURL.path) { print("もうあります: \(keyURL.path)。消してから作り直してください"); exit(1) }
    let key = Curve25519.Signing.PrivateKey()
    try FileManager.default.createDirectory(at: keyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try key.rawRepresentation.write(to: keyURL)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyURL.path)
    print("秘密鍵を保存: \(keyURL.path)")
    print("公開鍵（Toss/App/LicensePublicKey.swift に貼る）: \(key.publicKey.rawRepresentation.base64EncodedString())")
case "sign":
    guard args.count >= 2 else { print("名前かメールを 1 つ"); exit(1) }
    let name = args.dropFirst().joined(separator: " ")
    let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]; f.timeZone = .current
    let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    struct Payload: Codable { var n: String; var i: String; var v: Int }
    let payload = try encoder.encode(Payload(n: name, i: f.string(from: Date()), v: 1))
    let sig = try loadKey().signature(for: payload)
    print(["TOSS1", base64url(payload), base64url(sig)].joined(separator: "."))
case "verify":
    guard args.count == 2 else { print("鍵を 1 つ"); exit(1) }
    let parts = args.last!.split(separator: ".").map(String.init)
    guard parts.count == 3, let payload = base64urlDecode(parts[1]), let sig = base64urlDecode(parts[2]) else { print("形が違います"); exit(1) }
    let ok = loadKey().publicKey.isValidSignature(sig, for: payload)
    print(ok ? "OK: \(String(data: payload, encoding: .utf8) ?? "")" : "署名が合いません")
    exit(ok ? 0 : 1)
default:
    print("gen | sign <名前> | verify <鍵>")
}
