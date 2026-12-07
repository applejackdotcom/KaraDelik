import Foundation
import Vision
import ImageIO
import AppKit

let trLocale = Locale(identifier: "tr_TR")

// MARK: - Ayarlar

enum Config {
    static let holeFolderName = "Kara Delik"
    static let miscFolderName = "Tekiller"
    static let indexFileName = ".karadelik-index.json"
    static var desktop: URL {
        if let d = ProcessInfo.processInfo.environment["KARADELIK_DESKTOP"] { return URL(fileURLWithPath: d) }  // test için
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }
    static var root: URL { desktop.appendingPathComponent(holeFolderName) }
    static let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "webp", "bmp"]
    static let screenshotPrefixes = ["Screenshot", "Screen Shot", "Ekran Resmi", "Ekran Görüntüsü",
                                     "Bildschirmfoto", "Capture d’écran", "Captura de pantalla", "Schermata"]

    // Benzerlik eşikleri (VNFeaturePrint revizyon 2 mesafesi + OCR kelime örtüşmesi)
    static var visualStrong = 0.50   // bu mesafenin altı: görsel olarak kesin benzer
    static var visualLoose = 0.65    // bu mesafenin altı + yeterli metin örtüşmesi: benzer
    static var textNeeded = 0.20     // Jaccard
    static var textStrong = 0.45     // görsel ne olursa olsun, metin bu kadar örtüşüyorsa benzer
}

func isImage(_ url: URL) -> Bool { Config.imageExts.contains(url.pathExtension.lowercased()) }

func isScreenshot(_ url: URL) -> Bool {
    guard isImage(url) else { return false }
    let name = url.lastPathComponent.precomposedStringWithCanonicalMapping
    if name.hasPrefix(".") { return false }
    if getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0 { return true }
    return Config.screenshotPrefixes.contains { name.hasPrefix($0) }
}

func thumbnail(_ url: URL, max: Int = 260) -> NSImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                 kCGImageSourceThumbnailMaxPixelSize: max,
                                 kCGImageSourceCreateThumbnailWithTransform: true]
    guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
    return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
}

// MARK: - Modeller

struct TextLine: Codable { var text: String; var h: Double; var top: Double }
struct Signature: Codable { var fp: Data; var lines: [TextLine]; var app: String? }

final class Item {
    var url: URL
    let key: String
    let sig: Signature
    let fp: VNFeaturePrintObservation
    let words: Set<String>

    init?(url: URL, key: String, sig: Signature) {
        guard let fp = try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: sig.fp)
        else { return nil }
        self.url = url; self.key = key; self.sig = sig; self.fp = fp
        self.words = Words.set(sig.lines)
    }
}

// MARK: - Görüntü analizi (Vision: görsel parmak izi + OCR)

enum Analyzer {
    static func key(for url: URL) -> String? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = a[.size] as? NSNumber else { return nil }
        return url.lastPathComponent.precomposedStringWithCanonicalMapping + "|" + size.stringValue
    }

    static func analyze(_ url: URL, app: String?) -> Signature? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2200,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }

        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        let fpReq = VNGenerateImageFeaturePrintRequest()
        let textReq = VNRecognizeTextRequest()
        textReq.recognitionLevel = .accurate
        textReq.usesLanguageCorrection = true
        let supported = (try? textReq.supportedRecognitionLanguages()) ?? ["en-US"]
        textReq.recognitionLanguages = ["tr-TR", "en-US"].filter { supported.contains($0) }
        do { try handler.perform([fpReq, textReq]) } catch { return nil }

        guard let fp = fpReq.results?.first,
              let fpData = try? NSKeyedArchiver.archivedData(withRootObject: fp, requiringSecureCoding: true)
        else { return nil }
        let lines: [TextLine] = (textReq.results ?? []).compactMap { obs in
            guard let c = obs.topCandidates(1).first, c.confidence > 0.35 else { return nil }
            return TextLine(text: c.string, h: Double(obs.boundingBox.height), top: Double(obs.boundingBox.maxY))
        }
        return Signature(fp: fpData, lines: lines, app: app)
    }
}

// MARK: - Kelimeler

enum Words {
    static let stop: Set<String> = [
        // en
        "the", "and", "for", "with", "you", "your", "this", "that", "are", "from", "not", "was", "were", "have",
        "has", "had", "but", "all", "can", "will", "our", "out", "about", "into", "more", "new", "one", "two",
        "how", "what", "when", "where", "who", "why", "its", "his", "her", "they", "them", "then", "than",
        "there", "here", "use", "using", "also", "any", "may", "just", "some", "get", "see", "now", "only",
        "other", "screenshot", "file", "edit", "view", "window", "help", "history", "bookmarks", "profiles",
        "tab", "tabs", "format", "tools", "insert", "search", "share", "open", "close", "save", "cancel",
        "done", "settings", "menu", "home", "back", "next", "untitled",
        // tr
        "bir", "ile", "için", "icin", "şu", "çok", "daha", "gibi", "olarak", "olan", "ama", "veya", "her",
        "kadar", "sonra", "önce", "göre", "değil", "var", "yok", "dosya", "düzen", "görüntü", "görüntüle",
        "pencere", "yardım", "geçmiş", "git", "sekme", "ara", "paylaş", "kapat", "kaydet", "iptal", "ayarlar",
        "adsız", "yer", "imleri",
        // web
        "https", "http", "www", "com", "org", "net", "html",
    ]

    static func split(_ s: String) -> [String] {
        s.lowercased().replacingOccurrences(of: "\u{0307}", with: "")   // İngilizce "I" → "ı" olmasın
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 3 && !stop.contains($0) }
    }

    static func set(_ lines: [TextLine]) -> Set<String> { Set(lines.flatMap { split($0.text) }) }

    static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        if a.isEmpty || b.isEmpty { return 0 }
        return Double(a.intersection(b).count) / Double(a.union(b).count)
    }
}

// MARK: - Kümeleme motoru

final class Engine {
    struct Group { var name: String; var folder: URL?; var items: [Item] }
    enum Decision { case join(Int), pair(name: String, miscIdx: [Int]), alone }

    var groups: [Group] = []
    var misc: [Item] = []

    static func visual(_ a: Item, _ b: Item) -> Double {
        var d: Float = 0
        do { try a.fp.computeDistance(&d, to: b.fp) } catch { return 99 }
        return Double(d)
    }

    /// nil = benzer değil; aksi halde daha küçük = daha benzer
    static func score(_ a: Item, _ b: Item) -> Double? {
        let v = visual(a, b)
        let j = Words.jaccard(a.words, b.words)
        let similar = v < Config.visualStrong
            || (v < Config.visualLoose && j >= Config.textNeeded)
            || (j >= Config.textStrong && min(a.words.count, b.words.count) >= 6)
        return similar ? v - j : nil
    }

    func decide(_ x: Item) -> Decision {
        var bestGroup: (s: Double, i: Int)?
        for (gi, g) in groups.enumerated() {
            for it in g.items.suffix(60) {
                if let s = Engine.score(x, it), s < (bestGroup?.s ?? .infinity) { bestGroup = (s, gi) }
            }
        }
        var bestMisc: (s: Double, i: Int)?
        for (mi, it) in misc.enumerated() {
            if let s = Engine.score(x, it), s < (bestMisc?.s ?? .infinity) { bestMisc = (s, mi) }
        }
        if let g = bestGroup, g.s <= (bestMisc?.s ?? .infinity) { return .join(g.i) }
        if let m = bestMisc {
            let anchor = misc[m.i]
            let idx = misc.indices.filter { $0 == m.i || Engine.score(misc[$0], x) != nil || Engine.score(misc[$0], anchor) != nil }
            return .pair(name: makeName([x] + idx.map { misc[$0] }), miscIdx: idx)
        }
        return .alone
    }

    var allItems: [Item] { groups.flatMap { $0.items } + misc }

    func uniqueName(_ base: String) -> String {
        let taken = Set(groups.map { $0.name.lowercased(with: trLocale) } + [Config.miscFolderName.lowercased(with: trLocale)])
        var name = base, n = 2
        while taken.contains(name.lowercased(with: trLocale)) { name = "\(base) \(n)"; n += 1 }
        return name
    }

    /// Ortak kelimelerden (büyük yazı + bu kümeye özgü olanlar öne çıkar) bir klasör adı üretir.
    func makeName(_ items: [Item]) -> String {
        let all = allItems + items
        let n = Double(all.count)
        var df: [String: Int] = [:]
        for it in all { for w in it.words { df[w, default: 0] += 1 } }

        var counts: [String: Int] = [:]
        for it in items { for w in it.words { counts[w, default: 0] += 1 } }
        let need = items.count <= 2 ? items.count : Int(ceil(Double(items.count) * 0.6))
        let common = Set(counts.filter { $0.value >= need }.map { $0.key })

        var score: [String: Double] = [:], order: [String: Int] = [:], pos = 0
        for l in items[0].sig.lines.sorted(by: { $0.top > $1.top }) {
            let t = l.text.trimmingCharacters(in: .whitespaces)
            let urlLike = t.contains("/") || t.contains("www") || (t.contains(".") && !t.contains(" "))
            for w in Words.split(l.text) where common.contains(w) {
                if w.allSatisfy({ $0.isNumber }) { continue }
                let idf = log((n + 1) / Double(df[w, default: 0] + 1)) + 0.3
                let s = l.h * idf * (l.top > 0.85 ? 1.3 : 1.0) * (w.count >= 4 ? 1.15 : 1.0) * (urlLike ? 0.3 : 1.0)
                score[w] = max(score[w] ?? 0, s)
                if order[w] == nil { order[w] = pos; pos += 1 }
            }
        }
        let top = score.sorted { $0.value > $1.value }.prefix(3).map { $0.key }.sorted { order[$0]! < order[$1]! }
        var name = top.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")

        let apps = Set(items.compactMap { $0.sig.app })
        if apps.count == 1, let app = apps.first, items.allSatisfy({ $0.sig.app != nil }) {
            name = name.isEmpty ? app : "\(app) – \(name)"
        }
        if name.isEmpty, let line = items[0].sig.lines
            .filter({ $0.text.filter(\.isLetter).count >= 4 })
            .max(by: { $0.h < $1.h }) {
            name = String(line.text.prefix(32))
        }
        return Engine.sanitize(name.isEmpty ? "Grup" : name)
    }

    static func sanitize(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while out.hasPrefix(".") { out.removeFirst() }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(out.prefix(48))
    }

    /// Bellekte uygula (dry-run için)
    @discardableResult func apply(_ x: Item, _ d: Decision) -> String {
        switch d {
        case .join(let gi):
            groups[gi].items.append(x); return groups[gi].name
        case .pair(let name, let idx):
            let members = idx.map { misc[$0] }
            for i in idx.sorted(by: >) { misc.remove(at: i) }
            let final = uniqueName(name)
            groups.append(Group(name: final, folder: nil, items: members + [x]))
            return final
        case .alone:
            misc.append(x); return Config.miscFolderName
        }
    }
}

// MARK: - Kütüphane: klasörler gerçek kaynak, imzalar önbellekte

struct AbsorbResult { let group: String; let isNew: Bool; let finalURL: URL }

final class Library {
    let fm = FileManager.default
    private(set) var cache: [String: Signature] = [:]
    private var items: [String: Item] = [:]

    var root: URL { Config.root }
    var miscURL: URL { root.appendingPathComponent(Config.miscFolderName) }
    var indexURL: URL { root.appendingPathComponent(Config.indexFileName) }

    init() {
        if let d = try? Data(contentsOf: indexURL),
           let c = try? JSONDecoder().decode([String: Signature].self, from: d) { cache = c }
    }

    func knows(_ url: URL) -> Bool { Analyzer.key(for: url).map { cache[$0] != nil } ?? false }

    func save() {
        ensureRoot()
        if let d = try? JSONEncoder().encode(cache) { try? d.write(to: indexURL, options: .atomic) }
    }

    func ensureRoot() { try? fm.createDirectory(at: miscURL, withIntermediateDirectories: true) }

    func isDir(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }

    func images(in dir: URL) -> [URL] {
        let list = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey],
                                                 options: [.skipsHiddenFiles])) ?? []
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return list.filter(isImage).sorted { date($0) < date($1) }
    }

    func subfolders() -> [URL] {
        ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                      options: [.skipsHiddenFiles])) ?? []).filter(isDir)
    }

    func item(for url: URL, app: String? = nil) -> Item? {
        guard let key = Analyzer.key(for: url) else { return nil }
        if let it = items[key] { it.url = url; return it }
        let sig: Signature
        if let s = cache[key] { sig = s } else {
            guard let s = Analyzer.analyze(url, app: app) else { return nil }
            sig = s; cache[key] = s
        }
        guard let it = Item(url: url, key: key, sig: sig) else { return nil }
        items[key] = it
        return it
    }

    func buildEngine() -> Engine {
        ensureRoot()
        let e = Engine()
        for d in subfolders() {
            let its = images(in: d).compactMap { item(for: $0) }
            if d.lastPathComponent == Config.miscFolderName { e.misc = its }
            else { e.groups.append(.init(name: d.lastPathComponent, folder: d, items: its)) }
        }
        return e
    }

    @discardableResult func move(_ url: URL, to dir: URL) -> URL? {
        let ext = url.pathExtension, base = url.deletingPathExtension().lastPathComponent
        var dest = dir.appendingPathComponent(url.lastPathComponent), n = 2
        while fm.fileExists(atPath: dest.path) {
            dest = dir.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext); n += 1
        }
        do { try fm.moveItem(at: url, to: dest) } catch { NSLog("KaraDelik taşıma hatası: \(error)"); return nil }
        return dest
    }

    func absorb(_ url: URL, app: String?) -> AbsorbResult? {
        guard let x = item(for: url, app: app) else { return nil }
        let e = buildEngine()
        defer { save() }
        switch e.decide(x) {
        case .join(let gi):
            let g = e.groups[gi]
            guard let dest = move(url, to: g.folder!) else { return nil }
            return AbsorbResult(group: g.name, isNew: false, finalURL: dest)
        case .pair(let name, let idx):
            let folder = root.appendingPathComponent(e.uniqueName(name))
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for i in idx { move(e.misc[i].url, to: folder) }
            guard let dest = move(url, to: folder) else { return nil }
            return AbsorbResult(group: folder.lastPathComponent, isNew: true, finalURL: dest)
        case .alone:
            guard let dest = move(url, to: miscURL) else { return nil }
            return AbsorbResult(group: Config.miscFolderName, isNew: false, finalURL: dest)
        }
    }

    func totalCount() -> Int { subfolders().reduce(0) { $0 + images(in: $1).count } }
}
