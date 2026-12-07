import Foundation

/// Komut satırı modları (dosyalara dokunmaz):
///   KaraDelik --dry-run <klasör>   kümelemeyi simüle eder ve sonucu yazdırır
///   KaraDelik --matrix  <klasör>   her görüntünün en yakın komşularını yazdırır (eşik ayarı için)
enum CLI {
    static func run(_ args: [String]) {
        let mode = args[1]
        let dir = URL(fileURLWithPath: args.count > 2 ? (args[2] as NSString).expandingTildeInPath : Config.desktop.path)
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { mode == "--all" ? isImage($0) : isScreenshot($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        print("\(files.count) görüntü analiz ediliyor…")
        let items: [Item] = files.compactMap { u in
            guard let key = Analyzer.key(for: u), let s = Analyzer.analyze(u, app: nil) else { return nil }
            return Item(url: u, key: key, sig: s)
        }

        if mode == "--matrix" {
            for a in items {
                let near = items.filter { $0 !== a }
                    .map { (b: $0, v: Engine.visual(a, $0), j: Words.jaccard(a.words, $0.words)) }
                    .sorted { $0.v < $1.v }.prefix(4)
                print("\n\(a.url.lastPathComponent)  [\(a.words.count) kelime]")
                for n in near {
                    let mark = Engine.score(a, n.b) != nil ? "✓" : " "
                    print(String(format: "  %@ v=%.3f j=%.2f  %@", mark, n.v, n.j, n.b.url.lastPathComponent))
                }
            }
            return
        }

        let e = Engine()
        for x in items { e.apply(x, e.decide(x)) }
        for g in e.groups {
            print("\n📁 \(g.name)  (\(g.items.count))")
            for it in g.items { print("   • \(it.url.lastPathComponent)") }
        }
        print("\n📁 \(Config.miscFolderName)  (\(e.misc.count))")
        for it in e.misc { print("   • \(it.url.lastPathComponent)") }
    }
}
