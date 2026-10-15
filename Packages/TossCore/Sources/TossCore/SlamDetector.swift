import Foundation

/// 叩く（スラム）の判定。カーソルがノッチの下端を、上向きに、速く横切ったかを見る。
/// 座標は Cocoa のスクリーン座標（y は上が正）。ボタンを押していない移動だけを渡すこと。
public struct SlamDetector: Sendable, Equatable {
    public struct Sample: Sendable, Equatable {
        public var x: Double
        public var y: Double
        /// 秒
        public var time: TimeInterval
        public init(x: Double, y: Double, time: TimeInterval) {
            self.x = x
            self.y = y
            self.time = time
        }
    }

    /// 的。ノッチの下端の y と、左右の範囲。
    public struct Target: Sendable, Equatable {
        public var minX: Double
        public var maxX: Double
        public var bottomY: Double
        /// 左右の遊び（pt）
        public var slack: Double
        public init(minX: Double, maxX: Double, bottomY: Double, slack: Double = 24) {
            self.minX = minX
            self.maxX = maxX
            self.bottomY = bottomY
            self.slack = slack
        }
    }

    /// 上向きの速さの下限（pt / ms）。「中」は 1.0。
    public var threshold: Double
    /// これより間が空いた 2 点は見ない（秒）。
    public var maxSampleGap: TimeInterval
    /// 連続で発火しない間（秒）。
    public var cooldown: TimeInterval

    public init(threshold: Double = 1.0, maxSampleGap: TimeInterval = 0.16, cooldown: TimeInterval = 0.7) {
        self.threshold = threshold
        self.maxSampleGap = maxSampleGap
        self.cooldown = cooldown
    }

    /// previous から current への移動が、的の下端を上向きに、閾値より速く横切ったら true。
    public func isSlam(from previous: Sample, to current: Sample, target: Target) -> Bool {
        let dt = current.time - previous.time
        guard dt > 0, dt <= maxSampleGap else { return false }
        guard previous.y < target.bottomY, current.y >= target.bottomY else { return false }
        let velocity = (current.y - previous.y) / (dt * 1000)
        guard velocity >= threshold else { return false }
        let ratio = (target.bottomY - previous.y) / (current.y - previous.y)
        let xAtCrossing = previous.x + (current.x - previous.x) * ratio
        return xAtCrossing >= target.minX - target.slack && xAtCrossing <= target.maxX + target.slack
    }
}

/// 設定の「叩く」。1.0 は中とオフだけ。
public enum SlamSensitivity: String, Codable, Sendable, CaseIterable {
    case medium, off

    public var threshold: Double? {
        switch self {
        case .medium: return 1.0
        case .off: return nil
        }
    }
}
