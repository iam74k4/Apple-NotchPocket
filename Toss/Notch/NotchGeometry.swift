import AppKit

/// ノッチの矩形。実機のノッチは safeAreaInsets と auxiliary areas から、非搭載機は上端中央の仮想の的。
struct NotchGeometry {
    static let wingWidth: CGFloat = 40
    /// 仕舞ったウインドウのタブがあるときの翼（右にグリフが 2 つ並ぶ）
    static let wideWingWidth: CGFloat = 68
    static let residentHeight: CGFloat = 24
    static let glow: CGFloat = 8
    /// 呑み込みの膨らみと光がはみ出す分。パネルの枠はこの分だけ広く取り、描画は上端中央に寄せる。
    static let overshoot: CGFloat = 24
    static let virtualSize = CGSize(width: 200, height: 24)

    let screen: NSScreen

    /// TOSS_PILL=1 で起動すると、ノッチがあっても非搭載機の的（ピル）で動く。確認用
    var hasNotch: Bool { screen.safeAreaInsets.top > 0 && ProcessInfo.processInfo.environment["TOSS_PILL"] == nil }

    /// スクリーン座標（y は上が正）。
    var notchRect: CGRect {
        let frame = screen.frame
        if hasNotch, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let top = screen.safeAreaInsets.top
            return CGRect(x: left.maxX, y: frame.maxY - top, width: right.minX - left.maxX, height: top)
        }
        return CGRect(x: frame.midX - Self.virtualSize.width / 2, y: frame.maxY - Self.virtualSize.height,
                      width: Self.virtualSize.width, height: Self.virtualSize.height)
    }

    /// ノッチのパネルの枠。左右に翼、下に住人と光、さらに膨らみがはみ出す余白の分だけ広い。
    var panelFrame: CGRect { Self.panelFrame(for: notchRect) }

    static func panelFrame(for notch: CGRect) -> CGRect {
        CGRect(x: notch.minX - wideWingWidth - overshoot, y: notch.minY - residentHeight - glow - overshoot,
               width: notch.width + (wideWingWidth + overshoot) * 2, height: notch.height + residentHeight + glow + overshoot)
    }

    /// ポケットの枠。ノッチの下 6pt、中央揃え。
    static func pocketFrame(below notch: CGRect, width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: notch.midX - width / 2, y: notch.minY - 6 - height, width: width, height: height)
    }

    /// 内蔵ディスプレイ（ノッチがある画面）。なければメインの画面。
    static func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }
}
