// アプリアイコンを描いて、AppIcon.appiconset に書き出す。
//   swift design/icon/make-icon.swift
// 方向: 黒いノッチの形に、ノムの目が 2 つ。文字なし。
import AppKit

let sizes: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
let outDir = URL(fileURLWithPath: "Toss/Resources/Assets.xcassets/AppIcon.appiconset")

func draw(px: Int) -> NSImage {
    let s = CGFloat(px)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else { return image }
    // 背景: macOS の角丸（約 22.4%）。深い青緑から黒へ
    let inset = s * 0.05
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let path = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.224, cornerHeight: rect.height * 0.224, transform: nil)
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let colors = [CGColor(red: 0.11, green: 0.50, blue: 0.59, alpha: 1), CGColor(red: 0.04, green: 0.16, blue: 0.24, alpha: 1)] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])
    // 上のメニューバーの帯（少し暗く）
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
    ctx.fill(CGRect(x: rect.minX, y: rect.maxY - rect.height * 0.24, width: rect.width, height: rect.height * 0.24))
    // ノッチ: 上端中央から下がる黒い形。下の角が丸い。住人の分だけ下に長い
    let nw = rect.width * 0.46, nh = rect.height * 0.34
    let nx = rect.midX - nw / 2, ny = rect.maxY - nh
    let r = nw * 0.16
    let notch = CGMutablePath()
    notch.move(to: CGPoint(x: nx, y: rect.maxY + 1))
    notch.addLine(to: CGPoint(x: nx, y: ny + r))
    notch.addArc(tangent1End: CGPoint(x: nx, y: ny), tangent2End: CGPoint(x: nx + r, y: ny), radius: r)
    notch.addLine(to: CGPoint(x: nx + nw - r, y: ny))
    notch.addArc(tangent1End: CGPoint(x: nx + nw, y: ny), tangent2End: CGPoint(x: nx + nw, y: ny + r), radius: r)
    notch.addLine(to: CGPoint(x: nx + nw, y: rect.maxY + 1))
    notch.closeSubpath()
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.addPath(notch); ctx.fillPath()
    // 縁の光（青緑）
    ctx.setStrokeColor(CGColor(red: 0.30, green: 0.78, blue: 0.83, alpha: 0.9))
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.setShadow(offset: .zero, blur: s * 0.03, color: CGColor(red: 0.30, green: 0.78, blue: 0.83, alpha: 0.9))
    ctx.addPath(notch); ctx.strokePath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    // 目: 白い楕円に、黒い瞳と光
    let ew = nw * 0.23, eh = ew * 0.86
    let ey = ny + nh * 0.30
    for cx in [rect.midX - nw * 0.19, rect.midX + nw * 0.19] {
        let eye = CGRect(x: cx - ew / 2, y: ey - eh / 2, width: ew, height: eh)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fillEllipse(in: eye)
        let pw = ew * 0.52
        let pupil = CGRect(x: cx - pw / 2 + ew * 0.04, y: ey - pw / 2 - eh * 0.04, width: pw, height: pw)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1))
        ctx.fillEllipse(in: pupil)
        let hl = pw * 0.34
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: pupil.minX + pw * 0.12, y: pupil.maxY - hl - pw * 0.12, width: hl, height: hl))
    }
    ctx.restoreGState()
    image.unlockFocus()
    return image
}

func png(_ image: NSImage, px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var entries: [[String: Any]] = []
for (pt, scale) in sizes {
    let px = pt * scale
    let name = "icon_\(pt)x\(pt)@\(scale)x.png"
    try! png(draw(px: px), px: px).write(to: outDir.appendingPathComponent(name))
    entries.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(pt)x\(pt)"])
}
let json = try! JSONSerialization.data(withJSONObject: ["images": entries, "info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys])
try! json.write(to: outDir.appendingPathComponent("Contents.json"))
print("wrote \(entries.count) icons")
