import SwiftUI
import AppKit

// MARK: - Görsel durum

struct Absorbing: Identifiable {
    let id = UUID()
    let image: NSImage
    let start: Date
    let angle: Double
}

final class HoleModel: ObservableObject {
    @Published var absorbing: [Absorbing] = []
    @Published var flashAt: Date = .distantPast
    @Published var total = 0
    @Published var toast: String?
    @Published var dropHover = false
    @Published var busy = false
    @Published var visible = true
    @Published var mouseInside = false { didSet { poke() } }
    @Published private(set) var awake = false

    /// Dönüş açısı zamanla biriktirilir; hız değişince parçacıklar zıplamaz.
    var phase = 0.0, speed = 0.0, lastT: Double?
    private var sleepWork: DispatchWorkItem?

    var wantsMotion: Bool { !absorbing.isEmpty || dropHover || busy || mouseInside }

    /// Bir etkileşim oldu: uyan; etkileşim bitince yavaşlayıp dur.
    func poke() {
        if !awake { lastT = nil; awake = true }
        sleepWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.wantsMotion { self.poke() } else { self.awake = false }
        }
        sleepWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
    }

    static let duration = 1.6

    func swallow(_ image: NSImage?, label: String) {
        let img = image ?? NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!
        let item = Absorbing(image: img, start: Date(), angle: .random(in: 0..<(2 * .pi)))
        absorbing.append(item)
        poke()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration) { [weak self] in
            guard let self else { return }
            self.absorbing.removeAll { $0.id == item.id }
            self.flashAt = Date()
            self.toast = label
            let shown = label
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { if self.toast == shown { self.toast = nil } }
        }
    }
}

// MARK: - Kara delik çizimi

struct Particle {
    let r, a0, size, heat, speed: Double

    static func make() -> Particle {
        let u = Double.random(in: 0...1)
        let r = 1.55 + pow(u, 1.7) * 2.1
        return Particle(r: r, a0: .random(in: 0..<(2 * .pi)), size: .random(in: 0.7...2.3),
                        heat: max(0, 1 - (r - 1.55) / 2.1), speed: 1.25 / pow(r, 1.5))
    }
}

struct BlackHoleCanvas: View {
    @ObservedObject var model: HoleModel
    static let particles: [Particle] = (0..<560).map { _ in Particle.make() }

    var body: some View {
        // Boşta tamamen durur (CPU ~0); fareyle üzerine gelince ya da yutarken canlanır.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !model.visible || !model.awake)) { tl in
            Canvas { ctx, size in
                BlackHoleCanvas.draw(&ctx, size: size, now: tl.date, model: model)
            }
        }
    }

    static func color(_ p: Particle, _ a: Double, boost: Double) -> Color {
        let h = p.heat
        let doppler = 0.7 + 0.45 * cos(a)              // yaklaşan taraf daha parlak
        return Color(red: 1.0, green: 0.38 + 0.55 * h, blue: 0.12 + 0.7 * h * h)
            .opacity(min(1, (0.25 + 0.6 * h) * doppler * (1 + boost)))
    }

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, now: Date, model: HoleModel) {
        let t = now.timeIntervalSinceReferenceDate
        let flash = max(0, 1 - now.timeIntervalSince(model.flashAt) / 0.9)
        let hover = model.dropHover ? 1.0 : 0.0
        let pull = model.absorbing.isEmpty ? 0.0 : 1.0
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = 28.0 * (1 + 0.12 * flash + 0.1 * hover)
        let tilt = 0.30
        let target = model.wantsMotion ? 1.0 + 1.5 * flash + 1.2 * pull + 0.8 * hover : 0.0
        let dt = min(0.1, model.lastT.map { t - $0 } ?? 0)
        model.lastT = t
        model.speed += (target - model.speed) * min(1, dt * 3)      // yumuşak hızlanma / yavaşlama
        model.phase += dt * model.speed
        let spin = model.phase

        // dış parıltı
        let g = R * 4.4
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - g, y: c.y - g * 0.62, width: g * 2, height: g * 1.24)),
                 with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.5, blue: 0.18).opacity(0.30 + 0.35 * flash + 0.25 * hover), .clear]),
                                       center: c, startRadius: R * 0.8, endRadius: g))

        var glow = ctx
        glow.blendMode = .plusLighter

        func pos(_ p: Particle) -> (CGPoint, Double) {
            let a = p.a0 + p.speed * spin
            return (CGPoint(x: c.x + cos(a) * p.r * R, y: c.y + sin(a) * p.r * R * tilt), a)
        }

        // diskin arka yarısı
        let count = (pull > 0 || hover > 0 || flash > 0) ? particles.count : particles.count / 2
        for p in particles.prefix(count) {
            let (q, a) = pos(p)
            guard sin(a) < 0 else { continue }
            let s = p.size * (0.8 + 0.4 * p.heat)
            glow.fill(Path(ellipseIn: CGRect(x: q.x - s, y: q.y - s * 0.6, width: s * 2, height: s * 1.2)),
                      with: .color(color(p, a, boost: flash)))
        }

        // kütleçekimsel merceklenme halkası (diskin arkası deliğin etrafında bükülür)
        glow.drawLayer { l in
            l.addFilter(.blur(radius: 4))
            l.stroke(Path(ellipseIn: CGRect(x: c.x - R * 1.32, y: c.y - R * 1.32, width: R * 2.64, height: R * 2.64)),
                     with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.8, blue: 0.5).opacity(0.9),
                                                             Color(red: 1, green: 0.4, blue: 0.1).opacity(0.35)]),
                                           startPoint: CGPoint(x: c.x, y: c.y - R * 1.3), endPoint: CGPoint(x: c.x, y: c.y + R * 1.3)),
                     lineWidth: 5 + 3 * flash)
        }

        // yutulan ekran görüntüleri: sarmal yörünge + spagettileşme
        for item in model.absorbing {
            let p = now.timeIntervalSince(item.start) / HoleModel.duration
            guard p >= 0, p < 1 else { continue }
            let e = pow(p, 1.6)
            let rad = (1 - e) * 108
            let ang = item.angle + e * 2.8 * .pi
            let at = CGPoint(x: c.x + cos(ang) * rad, y: c.y + sin(ang) * rad * 0.55)
            let base = 58 * (1 - 0.88 * e)
            let isz = item.image.size
            let aspect = isz.height > 0 ? isz.width / isz.height : 1.4
            let w = aspect >= 1 ? base : base * aspect
            let h = aspect >= 1 ? base / aspect : base
            var l = ctx
            l.opacity = p > 0.82 ? (1 - p) / 0.18 : min(1, p * 8)
            l.translateBy(x: at.x, y: at.y)
            l.rotate(by: .radians(ang))
            l.scaleBy(x: 1 + 1.9 * e, y: max(0.15, 1 - 0.75 * e))
            let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            l.clip(to: Path(roundedRect: rect, cornerRadius: 3))
            l.draw(l.resolve(Image(nsImage: item.image)), in: rect)
            l.stroke(Path(roundedRect: rect, cornerRadius: 3), with: .color(.white.opacity(0.8)), lineWidth: 1)
        }

        // olay ufku + foton halkası
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)), with: .color(.black))
        glow.stroke(Path(ellipseIn: CGRect(x: c.x - R * 1.04, y: c.y - R * 1.04, width: R * 2.08, height: R * 2.08)),
                    with: .color(Color(red: 1, green: 0.92, blue: 0.8).opacity(0.75 + 0.25 * flash)), lineWidth: 1.4)

        // diskin ön yarısı (deliğin önünden geçer)
        for p in particles.prefix(count) {
            let (q, a) = pos(p)
            guard sin(a) >= 0 else { continue }
            let s = p.size * (0.8 + 0.4 * p.heat)
            glow.fill(Path(ellipseIn: CGRect(x: q.x - s, y: q.y - s * 0.6, width: s * 2, height: s * 1.2)),
                      with: .color(color(p, a, boost: flash)))
        }
    }
}

struct HoleRootView: View {
    @ObservedObject var model: HoleModel

    var body: some View {
        VStack(spacing: 0) {
            BlackHoleCanvas(model: model).frame(width: 250, height: 190)
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.55)))
                .animation(.easeInOut(duration: 0.25), value: label)
        }
        .frame(width: 250, height: 216)
    }

    var label: String {
        if model.dropHover { return "Bırak, yutayım…" }
        if let t = model.toast { return "→ \(t)" }
        if model.busy { return "Sindiriyor…" }
        return model.total == 0 ? "Kara Delik" : "\(model.total) görüntü yutuldu"
    }
}

// MARK: - Yığınlar (tıklayınca açılan panel)

struct GroupInfo: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let count: Int
    let thumbs: [NSImage]
}

struct StacksView: View {
    let groups: [GroupInfo]
    let open: (URL) -> Void
    let openRoot: () -> Void
    let absorbNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "circle.circle.fill").foregroundStyle(.orange)
                Text("Kara Delik").font(.headline)
                Spacer()
                Text("\(groups.reduce(0) { $0 + $1.count }) görüntü · \(groups.count) yığın")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(12)
            Divider()
            if groups.isEmpty {
                Text("Henüz hiçbir şey yutulmadı.\nMasaüstüne bir ekran görüntüsü düşür ya da buraya sürükle.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(28)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 16) {
                        ForEach(groups) { g in
                            StackTile(group: g).contentShape(Rectangle()).onTapGesture { open(g.url) }
                        }
                    }.padding(14)
                }.frame(maxHeight: 440)
            }
            Divider()
            HStack {
                Button("Klasörü Aç", action: openRoot)
                Spacer()
                Button("Masaüstündekileri Yut", action: absorbNow)
            }.padding(10)
        }.frame(width: 420)
    }
}

struct StackTile: View {
    let group: GroupInfo
    @State private var hover = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                let thumbs = Array(group.thumbs.prefix(3).enumerated())
                ForEach(thumbs.reversed(), id: \.offset) { i, img in
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 86, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.7), lineWidth: 1))
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                        .rotationEffect(.degrees(hover ? Double(i) * 11 - 6 : Double(i) * 5 - 3))
                        .offset(x: CGFloat(i) * (hover ? 10 : 4), y: CGFloat(-i) * (hover ? 6 : 3))
                }
            }
            .frame(height: 78)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hover)
            Text(group.name).font(.caption.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
            Text("\(group.count)").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(hover ? Color.primary.opacity(0.07) : .clear))
        .onHover { hover = $0 }
    }
}
