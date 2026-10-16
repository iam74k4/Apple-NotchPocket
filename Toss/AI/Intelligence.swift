import AppKit
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// この Mac で読めるか。オフや準備中なら、なぜ読まないのかを 1 行で伝える。製品の中では「AI」と言わない。
enum Intelligence {
    enum Status: Equatable {
        case available
        case notEnabled      // Apple Intelligence がオフ
        case notReady        // 入れたばかりで準備中（ダウンロード中）
        case notEligible     // この Mac では使えない

        /// ポケットの上に出す 1 行。読めるなら nil。
        var notice: String? {
            switch self {
            case .available: return nil
            case .notEnabled: return String(localized: "Apple Intelligence をオンにすると、投げた物を読んで次にやることを並べます")
            case .notReady: return String(localized: "読む準備をしています。終わったら、投げた物を読み始めます")
            case .notEligible: return String(localized: "この Mac では読めません。投げる、仕舞う、送るは使えます")
            }
        }

        /// 設定を開くボタンを出すか
        var canFix: Bool { self == .notEnabled }
    }

    static var status: Status {
#if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available: return .available
        case .unavailable(.appleIntelligenceNotEnabled): return .notEnabled
        case .unavailable(.modelNotReady): return .notReady
        case .unavailable: return .notEligible
        }
#else
        return .notEligible
#endif
    }

    /// システム設定の「Apple Intelligence と Siri」を開く。開けなければシステム設定そのもの。
    @MainActor
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension"), NSWorkspace.shared.open(url) { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
    }
}
