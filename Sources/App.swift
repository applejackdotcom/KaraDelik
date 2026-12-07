import AppKit
import SwiftUI
import ServiceManagement

// MARK: - Kara deliği taşıyan, sürüklenebilir, dosya kabul eden görünüm

final class HoleContainer: NSView {
    var onClick: (() -> Void)?
    var onMoved: ((NSPoint) -> Void)?
    var onDrop: (([URL]) -> Void)?
    var onHover: ((Bool) -> Void)?
    var menuProvider: (() -> NSMenu)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ p: NSPoint) -> NSView? { frame.contains(p) ? self : nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    var onMouseInside: ((Bool) -> Void)?
    override func mouseEntered(with event: NSEvent) { onMouseInside?(true) }
    override func mouseExited(with event: NSEvent) { onMouseInside?(false) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let win = window else { return }
        let start = NSEvent.mouseLocation, origin = win.frame.origin
        var dragged = false
        while let ev = win.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), ev.type != .leftMouseUp {
            let m = NSEvent.mouseLocation
            let dx = m.x - start.x, dy = m.y - start.y
            if !dragged, hypot(dx, dy) > 3 { dragged = true }
            if dragged { win.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy)) }
        }
        if dragged { onMoved?(win.frame.origin) } else { onClick?() }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let m = menuProvider?() { NSMenu.popUpContextMenu(m, with: event, for: self) }
    }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).filter(isImage)
    }
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        let ok = !urls(info).isEmpty
        onHover?(ok)
        return ok ? .move : []
    }
    override func draggingExited(_ info: NSDraggingInfo?) { onHover?(false) }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        onHover?(false)
        let u = urls(info)
        if u.isEmpty { return false }
        onDrop?(u)
        return true
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, checked: Bool = false, enabled: Bool = true, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
        isEnabled = enabled
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = HoleModel()
    let library = Library()
    let work = DispatchQueue(label: "karadelik.work", qos: .utility)
    let defaults = UserDefaults.standard

    var window: NSWindow!
    var statusItem: NSStatusItem!
    var popover: NSPopover?
    var dirSource: DispatchSourceFileSystemObject?
    var debounce: DispatchWorkItem?

    var ignored = Set<String>()      // bu oturumda dokunulmayacak masaüstü yolları
    var inFlight = Set<String>()
    var undoStack: [(name: String, original: URL)] = []
    var pending = 0 { didSet { model.busy = pending > 0 } }

    var autoAbsorb: Bool {
        get { defaults.object(forKey: "autoAbsorb") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoAbsorb") }
    }
    var alwaysOnTop: Bool {
        get { defaults.bool(forKey: "alwaysOnTop") }
        set { defaults.set(newValue, forKey: "alwaysOnTop"); applyLevel() }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupWindow()
        setupStatusItem()
        refreshCount()

        // Masaüstünde hâlihazırda duranlar
        let existing = desktopScreenshots().filter { !library.knows($0) }
        if !existing.isEmpty && !defaults.bool(forKey: "skipExistingPrompt") {
            askAboutExisting(existing)
        } else {
            existing.forEach { ignored.insert($0.path) }
        }
        startWatching()
    }

    // MARK: Pencere

    func setupWindow() {
        let size = NSSize(width: 250, height: 216)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var origin = NSPoint(x: screen.maxX - size.width - 30, y: screen.minY + 40)
        if let s = defaults.string(forKey: "holeOrigin") { origin = NSPointFromString(s) }

        window = NSWindow(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        applyLevel()

        let container = HoleContainer(frame: NSRect(origin: .zero, size: size))
        let host = NSHostingView(rootView: HoleRootView(model: model))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        container.onClick = { [weak self] in self?.showStacks() }
        container.onMoved = { [weak self] p in self?.defaults.set(NSStringFromPoint(p), forKey: "holeOrigin") }
        container.onHover = { [weak self] h in self?.model.dropHover = h; self?.model.poke() }
        container.onMouseInside = { [weak self] h in self?.model.mouseInside = h }
        container.onDrop = { [weak self] urls in self?.absorb(urls, app: nil) }
        container.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        window.contentView = container

        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                               object: window, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.model.visible = self.window.occlusionState.contains(.visible)
        }
        if !defaults.bool(forKey: "hidden") { window.orderFrontRegardless() }
    }

    func applyLevel() {
        window?.level = alwaysOnTop ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    // MARK: Menü

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "circle.circle.fill", accessibilityDescription: "Kara Delik")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        makeMenu().items.forEach { item in item.menu?.removeItem(item); menu.addItem(item) }
    }

    func makeMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(ClosureMenuItem("Yığınları Göster") { [weak self] in self?.showStacks() })
        m.addItem(ClosureMenuItem("Masaüstündekileri Şimdi Yut") { [weak self] in self?.absorbAllOnDesktop() })
        m.addItem(ClosureMenuItem("Kara Delik Klasörünü Aç") { [weak self] in self?.openRoot() })
        m.addItem(ClosureMenuItem("Son Yutulanı Geri Çıkar", enabled: !undoStack.isEmpty) { [weak self] in self?.undoLast() })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Otomatik Yut", checked: autoAbsorb) { [weak self] in
            guard let self else { return }
            self.autoAbsorb.toggle()
            if self.autoAbsorb { self.desktopScreenshots().forEach { self.ignored.insert($0.path) } }
        })
        m.addItem(ClosureMenuItem("Her Zaman Üstte", checked: alwaysOnTop) { [weak self] in self?.alwaysOnTop.toggle() })
        let hidden = defaults.bool(forKey: "hidden")
        m.addItem(ClosureMenuItem("Kara Deliği Göster", checked: !hidden) { [weak self] in
            guard let self else { return }
            self.defaults.set(!hidden, forKey: "hidden")
            if hidden { self.window.orderFrontRegardless() } else { self.window.orderOut(nil) }
        })
        let login = SMAppService.mainApp.status == .enabled
        m.addItem(ClosureMenuItem("Girişte Başlat", checked: login) {
            do { if login { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } }
            catch { NSLog("KaraDelik giriş öğesi: \(error)") }
        })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem("Kara Delik’ten Çık") { NSApp.terminate(nil) })
        return m
    }

    // MARK: Masaüstünü izleme

    func desktopScreenshots() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: Config.desktop, includingPropertiesForKeys: [.creationDateKey],
                                                       options: [.skipsHiddenFiles])) ?? [])
            .filter(isScreenshot)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func startWatching() {
        let fd = open(Config.desktop.path, O_EVTONLY)
        guard fd >= 0 else { NSLog("KaraDelik: Masaüstü izlenemiyor"); return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        src.setEventHandler { [weak self] in self?.scheduleScan() }
        src.setCancelHandler { close(fd) }
        src.resume()
        dirSource = src
    }

    func scheduleScan() {
        debounce?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.scan() }
        debounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: item)
    }

    func frontAppName() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication, let name = app.localizedName else { return nil }
        let skip = ["Finder", "Kara Delik", "KaraDelik", "screencaptureui", "Screenshot", "Ekran Resmi", "Ekran Görüntüsü"]
        return skip.contains(name) ? nil : name
    }

    func scan() {
        guard autoAbsorb else { return }
        let app = frontAppName()
        for url in desktopScreenshots() where !ignored.contains(url.path) && !inFlight.contains(url.path) {
            if library.knows(url) { ignored.insert(url.path); continue }   // kullanıcı geri çıkarmış
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let fresh = Date().timeIntervalSince(created) < 45
            inFlight.insert(url.path)
            waitUntilStable(url, attempts: 12) { [weak self] ok in
                guard let self else { return }
                if ok { self.process(url, app: fresh ? app : nil) } else { self.inFlight.remove(url.path) }
            }
        }
    }

    func waitUntilStable(_ url: URL, attempts: Int, last: Int64 = -1, done: @escaping (Bool) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? -1
            if size < 0 { return done(false) }
            if size > 0 && size == last { return done(true) }
            if attempts <= 0 { return done(false) }
            self.waitUntilStable(url, attempts: attempts - 1, last: size, done: done)
        }
    }

    // MARK: Yutma

    func absorb(_ urls: [URL], app: String?) {
        for u in urls where !inFlight.contains(u.path) {
            inFlight.insert(u.path)
            process(u, app: app)
        }
    }

    func absorbAllOnDesktop() {
        let all = desktopScreenshots()
        all.forEach { ignored.remove($0.path) }
        absorb(all, app: nil)
    }

    func process(_ url: URL, app: String?) {
        pending += 1
        work.async { [weak self] in
            guard let self else { return }
            let thumb = thumbnail(url)
            let result = self.library.absorb(url, app: app)
            let total = self.library.totalCount()
            DispatchQueue.main.async {
                self.pending -= 1
                self.inFlight.remove(url.path)
                guard let r = result else { return }
                self.undoStack.append((r.finalURL.lastPathComponent, url))
                if self.undoStack.count > 50 { self.undoStack.removeFirst() }
                self.model.swallow(thumb, label: r.isNew ? "Yeni yığın: \(r.group)" : r.group)
                DispatchQueue.main.asyncAfter(deadline: .now() + HoleModel.duration) { self.model.total = total }
            }
        }
    }

    func undoLast() {
        guard let last = undoStack.popLast() else { return }
        work.async { [weak self] in
            guard let self else { return }
            let fm = FileManager.default
            // dosya sonradan başka bir yığına taşınmış olabilir: adına göre ara
            let found = self.library.subfolders()
                .map { $0.appendingPathComponent(last.name) }
                .first { fm.fileExists(atPath: $0.path) }
            guard let src = found else { return }
            var dest = last.original, n = 2
            while fm.fileExists(atPath: dest.path) {
                dest = last.original.deletingLastPathComponent().appendingPathComponent(
                    "\(last.original.deletingPathExtension().lastPathComponent) \(n).\(last.original.pathExtension)"); n += 1
            }
            try? fm.moveItem(at: src, to: dest)
            let total = self.library.totalCount()
            DispatchQueue.main.async {
                self.ignored.insert(dest.path)
                self.model.total = total
                self.model.toast = "Geri çıkarıldı"
            }
        }
    }

    func refreshCount() {
        work.async { [weak self] in
            guard let self else { return }
            let t = self.library.totalCount()
            DispatchQueue.main.async { self.model.total = t }
        }
    }

    func askAboutExisting(_ existing: [URL]) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Masaüstünde \(existing.count) ekran görüntüsü var"
        a.informativeText = "Kara delik hepsini yutup benzerlerini aynı isimli klasörlerde toplasın mı? Hepsi masaüstündeki “\(Config.holeFolderName)” klasörüne gider; istediğin zaman geri alabilirsin."
        a.addButton(withTitle: "Hepsini Yut")
        a.addButton(withTitle: "Şimdilik Dokunma")
        a.showsSuppressionButton = true
        a.suppressionButton?.title = "Bir daha sorma"
        let r = a.runModal()
        if a.suppressionButton?.state == .on { defaults.set(true, forKey: "skipExistingPrompt") }
        if r == .alertFirstButtonReturn { absorb(existing, app: nil) }
        else { existing.forEach { ignored.insert($0.path) } }
    }

    // MARK: Yığınlar paneli

    func openRoot() {
        library.ensureRoot()
        NSWorkspace.shared.open(Config.root)
    }

    func showStacks() {
        if let p = popover, p.isShown { p.close(); return }
        work.async { [weak self] in
            guard let self else { return }
            let lib = self.library
            lib.ensureRoot()
            var infos: [GroupInfo] = lib.subfolders().compactMap { d in
                let imgs = lib.images(in: d)
                if imgs.isEmpty { return nil }
                return GroupInfo(name: d.lastPathComponent, url: d, count: imgs.count,
                                 thumbs: imgs.suffix(3).reversed().compactMap { thumbnail($0, max: 200) })
            }
            infos.sort { a, b in
                if (a.name == Config.miscFolderName) != (b.name == Config.miscFolderName) { return b.name == Config.miscFolderName }
                return a.count > b.count
            }
            DispatchQueue.main.async { self.presentStacks(infos) }
        }
    }

    func presentStacks(_ infos: [GroupInfo]) {
        let view = StacksView(groups: infos,
                              open: { [weak self] u in NSWorkspace.shared.open(u); self?.popover?.close() },
                              openRoot: { [weak self] in self?.openRoot(); self?.popover?.close() },
                              absorbNow: { [weak self] in self?.absorbAllOnDesktop(); self?.popover?.close() })
        let p = NSPopover()
        p.behavior = .transient
        p.contentViewController = NSHostingController(rootView: view)
        NSApp.activate(ignoringOtherApps: true)
        let v = window.contentView!
        p.show(relativeTo: NSRect(x: v.bounds.midX - 30, y: v.bounds.midY - 10, width: 60, height: 60), of: v, preferredEdge: .maxY)
        popover = p
    }
}
