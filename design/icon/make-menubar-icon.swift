// メニューバーのアイコン（テンプレート画像）。黒いノッチの形に、目が 2 つ。18pt、@1x と @2x。
//   swift design/icon/make-menubar-icon.swift
import AppKit

let outDir = URL(fileURLWithPath: "Toss/Resources/Assets.xcassets/MenuBarIcon.imageset")

func draw(scale: Int) -> Data {
    let pt: CGFloat = 18
    let px = Int(pt) * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    // ノッチ: 上辺から下がる形。幅 12、高さ 8、下の角 2.5
    let w: CGFloat = 12, h: CGFloat = 8, r: CGFloat = 2.5
    let x = (pt - w) / 2, top = pt - 3, bottom = top - h
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x, y: top))
    path.addLine(to: CGPoint(x: x, y: bottom + r))
    path.addArc(tangent1End: CGPoint(x: x, y: bottom), tangent2End: CGPoint(x: x + r, y: bottom), radius: r)
    path.addLine(to: CGPoint(x: x + w - r, y: bottom))
    path.addArc(tangent1End: CGPoint(x: x + w, y: bottom), tangent2End: CGPoint(x: x + w, y: bottom + r), radius: r)
    path.addLine(to: CGPoint(x: x + w, y: top))
    path.closeSubpath()
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.addPath(path); ctx.fillPath()
    // 上の帯（メニューバーの線）
    ctx.fill(CGRect(x: 2, y: top, width: pt - 4, height: 1.2))
    // 目: 抜き（透明）にして、瞳を黒で
    ctx.setBlendMode(.clear)
    for cx in [pt / 2 - 2.6, pt / 2 + 2.6] {
        ctx.fillEllipse(in: CGRect(x: cx - 1.6, y: bottom + 2.2, width: 3.2, height: 2.8))
    }
    ctx.setBlendMode(.normal)
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    for cx in [pt / 2 - 2.6, pt / 2 + 2.6] {
        ctx.fillEllipse(in: CGRect(x: cx - 0.7, y: bottom + 2.9, width: 1.4, height: 1.4))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try! draw(scale: 1).write(to: outDir.appendingPathComponent("menubar@1x.png"))
try! draw(scale: 2).write(to: outDir.appendingPathComponent("menubar@2x.png"))
let json = """
{
  "images" : [
    { "filename" : "menubar@1x.png", "idiom" : "universal", "scale" : "1x" },
    { "filename" : "menubar@2x.png", "idiom" : "universal", "scale" : "2x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 },
  "properties" : { "template-rendering-intent" : "template" }
}
"""
try! json.write(to: outDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("wrote menubar icon")
