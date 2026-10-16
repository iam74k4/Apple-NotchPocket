import AppKit
// pbkeep save <file> / pbkeep restore <file> : 一般のペーストボードを、型ごとのデータのまま保存して戻す
let a = CommandLine.arguments
let url = URL(fileURLWithPath: a[2])
let pb = NSPasteboard.general
if a[1] == "save" {
    let items: [[String: Data]] = (pb.pasteboardItems ?? []).map { item in
        var d: [String: Data] = [:]
        for t in item.types { if let data = item.data(forType: t) { d[t.rawValue] = data } }
        return d
    }
    try! PropertyListSerialization.data(fromPropertyList: items, format: .binary, options: 0).write(to: url)
    print("saved", items.count, "items", items.map { $0.keys.count })
} else {
    let items = try! PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as! [[String: Data]]
    pb.clearContents()
    let restored = items.map { d -> NSPasteboardItem in
        let it = NSPasteboardItem()
        for (t, data) in d { it.setData(data, forType: NSPasteboard.PasteboardType(t)) }
        return it
    }
    pb.writeObjects(restored)
    print("restored", restored.count)
}
