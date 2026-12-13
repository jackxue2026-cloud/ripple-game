import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    /// 往黑色（a<0）或白色（a>0）混
    init(hex: UInt32, shade a: Double) {
        let f = a < 0 ? 0.0 : 255.0, p = abs(a)
        func m(_ c: UInt32) -> Double { ((f - Double(c)) * p + Double(c)) / 255 }
        self.init(.sRGB, red: m(hex >> 16 & 0xFF), green: m(hex >> 8 & 0xFF), blue: m(hex & 0xFF), opacity: 1)
    }
}

private func levelColor(_ l: Int) -> UInt32 { l < 0 ? 0xFFFFFF : Palette.colors[min(l, Palette.colors.count - 1)] }

struct GameView: View {
    @State private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let inset = geo.safeAreaInsets
            ZStack {
                TimelineView(.animation) { timeline in
                    Canvas { ctx, size in
                        model.pond.layout(width: Double(size.width), height: Double(size.height),
                                          top: Double(inset.top) + 84, bottom: Double(size.height - max(inset.bottom, 12)) - 26)
                        model.frame(at: timeline.date)
                        PondPainter.draw(model: model, in: &ctx, size: size, date: timeline.date,
                                         chargeY: Double(size.height - max(inset.bottom, 12)) - 8)
                    }
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { model.touchDown($0.location) }
                        .onEnded { model.touchUp($0.location) }
                )

                HUD(model: model).padding(.top, 6)

                if let b = model.banner {
                    Text(b)
                        .font(.system(size: 38, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: Palette.accent))
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 4)
                        .scaleEffect(model.bannerScale)
                        .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 16)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.32)
                        .allowsHitTesting(false)
                }

                if model.phase == .title { TitlePanel(model: model).transition(.opacity) }
                if model.phase == .over { OverPanel(model: model).transition(.opacity) }
                if model.phase == .levels { LevelsPanel(model: model).transition(.opacity) }
                if model.phase == .won { WonPanel(model: model).transition(.opacity) }
                if model.phase == .lost { LostPanel(model: model).transition(.opacity) }
            }
        }
        .onChange(of: scenePhase) { _, p in if p == .active { model.synth.resume() } }
    }
}

// MARK: - 画布

enum PondPainter {
    static func draw(model: GameModel, in ctx: inout GraphicsContext, size: CGSize, date: Date, chargeY: Double) {
        let pond = model.pond
        let W = Double(size.width), H = Double(size.height), u = pond.u
        let t = date.timeIntervalSinceReferenceDate

        var c = ctx
        if pond.shake > 0 {
            c.translateBy(x: .random(in: -4...4) * pond.shake * 2, y: .random(in: -4...4) * pond.shake * 2)
        }

        // 水面底色
        let full = Path(CGRect(x: -20, y: -20, width: W + 40, height: H + 40))
        c.fill(full, with: .radialGradient(
            Gradient(colors: Palette.background.map { Color(hex: $0) }),
            center: CGPoint(x: W * 0.5, y: H * 0.35), startRadius: 0, endRadius: max(W, H) * 0.8))

        // 慢慢移动的水下光斑
        c.drawLayer { l in
            l.blendMode = .plusLighter
            for i in 0..<5 {
                let d = Double(i)
                let cx = W * (0.5 + 0.4 * sin(t * 0.13 + d * 1.7)), cy = H * (0.5 + 0.38 * cos(t * 0.11 + d * 2.3))
                let rr = max(W, H) * (0.25 + 0.05 * d)
                l.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.47, green: 0.9, blue: 0.94, opacity: 0.05), .clear]),
                    center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: rr))
            }
        }

        // 池塘上沿
        var line = Path(); line.move(to: CGPoint(x: 14, y: pond.top - 0.5)); line.addLine(to: CGPoint(x: W - 14, y: pond.top - 0.5))
        c.stroke(line, with: .color(.white.opacity(0.07)), lineWidth: 1)

        // 水波
        for w in pond.waves {
            let k = 1 - w.radius / (w.maxRadius * 1.15)
            for j in 0..<3 {
                let R = w.radius - Double(j) * u * 14
                if R <= 0 { continue }
                c.stroke(circle(w.x, w.y, R), with: .color(Color(red: 0.86, green: 0.98, blue: 1, opacity: k * (0.55 - Double(j) * 0.17))),
                         lineWidth: (2.6 - Double(j) * 0.7) * u * (1 + w.power * 0.5))
            }
        }

        // 按住时的蓄力圈
        if let h = model.hold, pond.running {
            let s = min(1, Date().timeIntervalSince(h.start) / Tuning.holdFull)
            var arc = Path()
            arc.addArc(center: CGPoint(x: h.x, y: h.y), radius: u * (16 + s * 30), startAngle: .degrees(-90),
                       endAngle: .degrees(-90 + 360 * max(0.001, s)), clockwise: false)
            c.stroke(arc, with: .color(.white.opacity(0.25 + s * 0.4)), lineWidth: 2)
            c.fill(circle(h.x, h.y, u * (10 + s * 10)), with: .color(.white.opacity(0.12)))
        }

        // 正在转的漩涡（画在水滴下面）
        for sw in pond.swirls { drawSwirl(&c, sw, u: u, t: t) }

        // 影子
        for d in pond.drops where !d.vortex {
            c.fill(Path(ellipseIn: CGRect(x: d.x + d.r * 0.18 - d.r * 0.98, y: d.y + d.r * 0.32 - d.r * 0.9,
                                          width: d.r * 1.96, height: d.r * 1.8)),
                   with: .color(Color(red: 0, green: 0.08, blue: 0.1, opacity: 0.28)))
        }

        // 水滴
        for d in pond.drops {
            let hex = levelColor(d.level)
            let r = d.r * (1 + 0.025 * sin(d.phase * 3))
            if r < 0.5 { continue }
            let body = circle(d.x, d.y, r)
            if d.wild { drawWild(&c, d, r: r, t: t); continue }
            if d.rock { drawRock(&c, d); continue }
            if d.vortex { drawVortexItem(&c, d, t: t); continue }
            c.fill(body, with: .radialGradient(
                Gradient(stops: [.init(color: .white.opacity(0.95), location: 0),
                                 .init(color: Color(hex: hex), location: 0.28),
                                 .init(color: Color(hex: hex, shade: -0.28), location: 1)]),
                center: CGPoint(x: d.x - r * 0.35, y: d.y - r * 0.4), startRadius: r * 0.1, endRadius: r * 1.25))
            c.stroke(body, with: .color(.white.opacity(0.35)), lineWidth: 1)
            if d.level > 0 {
                for k in 1...min(d.level, 4) {
                    c.stroke(circle(d.x, d.y, r * (1 - Double(k) * 0.14)), with: .color(.black.opacity(0.14)), lineWidth: 1.2)
                }
            }
            var hl = c
            hl.translateBy(x: d.x - r * 0.38, y: d.y - r * 0.45)
            hl.rotate(by: .radians(-0.6))
            hl.fill(Path(ellipseIn: CGRect(x: -r * 0.22, y: -r * 0.13, width: r * 0.44, height: r * 0.26)), with: .color(.white.opacity(0.8)))
            if d.level >= 7 {
                c.drawLayer { l in
                    l.blendMode = .plusLighter
                    l.fill(circle(d.x, d.y, r * 1.8), with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.25), .clear]),
                        center: CGPoint(x: d.x, y: d.y), startRadius: r * 0.8, endRadius: r * 1.8))
                }
            }
        }

        // 粒子和圆环
        for p in pond.particles {
            let k = 1 - p.t / p.life
            let col = Color(hex: levelColor(p.level))
            if p.ring {
                c.stroke(circle(p.x, p.y, p.vx * (1 - k * k) + 2), with: .color(col.opacity(k * 0.7)), lineWidth: 2 * k + 0.5)
            } else {
                c.fill(circle(p.x, p.y, p.size * k + 0.3), with: .color(col.opacity(k)))
            }
        }

        // 飘字
        for tx in pond.texts {
            let txt = Text(tx.text).font(.system(size: 18 * u, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: levelColor(tx.level)).opacity(1 - tx.t / 0.9))
            c.draw(txt, at: CGPoint(x: tx.x, y: tx.y))
        }

        // 大合成闪光
        if pond.flash > 0 {
            ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .color(.white.opacity(pond.flash * 0.3)))
        }

        guard pond.running else { return }

        // 危险时四周泛红
        if pond.danger > 0 {
            let a = min(0.55, 0.15 + pond.danger * 0.12)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .radialGradient(
                Gradient(stops: [.init(color: .clear, location: 0.55), .init(color: Color(hex: 0xFF5064, alpha: a), location: 1)]),
                center: CGPoint(x: W / 2, y: H / 2), startRadius: 0, endRadius: max(W, H) * 0.62))
        }

        // 水波次数
        for i in 0..<Tuning.maxCharges {
            let x = W / 2 + Double(i - 1) * 18
            ctx.fill(circle(x, chargeY, 4.5), with: .color(.white.opacity(i < pond.charges ? 0.9 : 0.18)))
            if i == pond.charges && pond.chargeProgress > 0 {
                var a = Path()
                a.addArc(center: CGPoint(x: x, y: chargeY), radius: 6.5, startAngle: .degrees(-90),
                         endAngle: .degrees(-90 + 360 * pond.chargeProgress), clockwise: false)
                ctx.stroke(a, with: .color(.white.opacity(0.6)), lineWidth: 1.5)
            }
        }

        // 池塘有多满（只在会冒新水滴的模式里显示）
        guard pond.level == nil || pond.level?.spawn == true else { return }
        let f = min(1, pond.fill / Tuning.fillLimit), mw = min(160, W * 0.4)
        ctx.fill(Path(CGRect(x: W / 2 - mw / 2, y: pond.top - 10, width: mw, height: 3)), with: .color(.white.opacity(0.1)))
        let fc: Color = f > 0.85 ? Color(hex: Palette.warn) : f > 0.65 ? Color(hex: Palette.accent) : .white.opacity(0.7)
        ctx.fill(Path(CGRect(x: W / 2 - mw / 2, y: pond.top - 10, width: mw * f, height: 3)), with: .color(fc))
    }

    /// 漩涡道具：深色圆片 + 转动的白色螺旋，快消失时闪烁
    private static func drawVortexItem(_ c: inout GraphicsContext, _ d: Drop, t: Double) {
        let r = d.r
        if r < 1 { return }
        let blink = d.age > Tuning.vortexLife - 3 ? 0.55 + 0.45 * sin(t * 14) : 1
        c.fill(circle(d.x, d.y, r * 1.35), with: .radialGradient(
            Gradient(colors: [.white.opacity(0.18 * blink), .clear]),
            center: CGPoint(x: d.x, y: d.y), startRadius: r * 0.6, endRadius: r * 1.35))
        c.fill(circle(d.x, d.y, r), with: .color(Color(hex: 0x0A2F38, alpha: 0.9)))
        var spiral = Path()
        let turns = 2.2, steps = 40
        for i in 0...steps {
            let k = Double(i) / Double(steps)
            let a = -t * 5 + k * turns * 2 * .pi
            let p = CGPoint(x: d.x + cos(a) * r * 0.85 * k, y: d.y + sin(a) * r * 0.85 * k)
            if i == 0 { spiral.move(to: p) } else { spiral.addLine(to: p) }
        }
        c.stroke(spiral, with: .color(.white.opacity(0.9 * blink)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        c.stroke(circle(d.x, d.y, r), with: .color(.white.opacity(0.6 * blink)), lineWidth: 1.5)
    }

    /// 转起来的漩涡：几圈旋转的弧线，越到中心越亮
    private static func drawSwirl(_ c: inout GraphicsContext, _ sw: Pond.Swirl, u: Double, t: Double) {
        let R = Tuning.vortexRadius * u
        let life = Tuning.vortexDuration
        let k = min(1, sw.t / 0.3) * min(1, (life - sw.t) / 0.4)
        let center = CGPoint(x: sw.x, y: sw.y)
        c.fill(circle(sw.x, sw.y, R), with: .radialGradient(
            Gradient(colors: [Color(hex: 0x041C22, alpha: 0.45 * k), .clear]),
            center: center, startRadius: 0, endRadius: R))
        for i in 0..<5 {
            let rr = R * (0.25 + 0.17 * Double(i))
            let a0 = -sw.t * (6 - Double(i)) + Double(i) * 1.3
            var arc = Path()
            arc.addArc(center: center, radius: rr, startAngle: .radians(a0), endAngle: .radians(a0 + 2.2), clockwise: false)
            c.stroke(arc, with: .color(.white.opacity((0.55 - Double(i) * 0.08) * k)),
                     style: StrokeStyle(lineWidth: 2.4 - Double(i) * 0.3, lineCap: .round))
        }
    }

    /// 石头：哑光灰色，带一点青苔
    private static func drawRock(_ c: inout GraphicsContext, _ d: Drop) {
        let r = d.r
        let body = circle(d.x, d.y, r)
        c.fill(body, with: .radialGradient(
            Gradient(colors: [Color(hex: 0x9AA7A6), Color(hex: 0x5E6B6B), Color(hex: 0x3A4546)]),
            center: CGPoint(x: d.x - r * 0.3, y: d.y - r * 0.35), startRadius: 0, endRadius: r * 1.2))
        c.fill(Path(ellipseIn: CGRect(x: d.x - r * 0.15, y: d.y + r * 0.25, width: r * 0.7, height: r * 0.35)),
               with: .color(Color(hex: 0x6E9E6A, alpha: 0.35)))
        c.stroke(body, with: .color(.black.opacity(0.25)), lineWidth: 1.5)
    }

    /// 彩虹滴：旋转的彩虹色 + 外圈光晕
    private static func drawWild(_ c: inout GraphicsContext, _ d: Drop, r: Double, t: Double) {
        let center = CGPoint(x: d.x, y: d.y)
        c.drawLayer { l in
            l.blendMode = .plusLighter
            l.fill(circle(d.x, d.y, r * 2.1), with: .radialGradient(
                Gradient(colors: [.white.opacity(0.22 + 0.1 * sin(t * 4)), .clear]),
                center: center, startRadius: r * 0.7, endRadius: r * 2.1))
        }
        let rainbow = Palette.colors.prefix(7).map { Color(hex: $0) } + [Color(hex: Palette.colors[0])]
        c.fill(circle(d.x, d.y, r), with: .conicGradient(Gradient(colors: rainbow), center: center, angle: .radians(t * 2)))
        c.fill(circle(d.x, d.y, r), with: .radialGradient(
            Gradient(colors: [.white.opacity(0.85), .white.opacity(0.1), .clear]),
            center: CGPoint(x: d.x - r * 0.35, y: d.y - r * 0.4), startRadius: 0, endRadius: r * 1.1))
        c.stroke(circle(d.x, d.y, r), with: .color(.white.opacity(0.7)), lineWidth: 1.5)
    }

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
}

// MARK: - 文字层

private let dim = Color.white.opacity(0.62)

private struct HUD: View {
    let model: GameModel
    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    if model.current != nil {
                        Text(model.goalLine)
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .contentTransition(.numericText())
                        Text(model.limitLine)
                            .font(.system(size: 15, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(dim)
                    } else {
                        Text("\(model.score)")
                            .font(.system(size: 44, weight: .semibold, design: .rounded))
                            .contentTransition(.numericText())
                            .animation(.snappy, value: model.score)
                        if model.phase == .playing {
                            MissionList(missions: model.board.missions, done: model.board.completedThisRun, size: 13)
                        }
                    }
                }
                .opacity(model.phase == .playing || model.phase == .over ? 1 : 0)
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 8) {
                        if model.phase == .playing {
                            RoundIcon(name: "xmark") {
                                withAnimation(.easeOut(duration: 0.3)) { model.quit() }
                            }
                            .accessibilityLabel("退出")
                        }
                        RoundIcon(name: model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill") { model.muted.toggle() }
                            .opacity(model.muted ? 0.5 : 1)
                            .accessibilityLabel(model.muted ? "打开声音" : "关闭声音")
                    }
                    if model.current == nil {
                        Text("最高 \(model.best)").font(.system(size: 14, design: .rounded)).foregroundStyle(dim)
                    }
                }
            }
            .padding(.horizontal, 20)
            Spacer()
        }
        .foregroundStyle(.white)
    }
}

private struct RoundIcon: View {
    let name: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 16, weight: .semibold)).frame(width: 40, height: 40)
                .background(.white.opacity(0.08), in: Circle())
        }
        .foregroundStyle(.white)
    }
}

private struct Dots: View {
    let upTo: Int
    var lit: Int? = nil      // 给了就只点亮到这一级，后面的显示成空心圈（还没收集到）
    var body: some View {
        HStack(spacing: 10) {
            ForEach(0...upTo, id: \.self) { l in
                if l <= (lit ?? upTo) {
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.9), Color(hex: Palette.colors[l]), Color(hex: Palette.colors[l], shade: -0.28)],
                                             center: UnitPoint(x: 0.3, y: 0.28), startRadius: 0, endRadius: 10))
                        .frame(width: 16, height: 16)
                } else {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 1.2).frame(width: 15, height: 15)
                }
            }
        }
    }
}

private struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(0.9)
            Color(red: 0.02, green: 0.13, blue: 0.16).opacity(0.45)
            VStack(spacing: 14) { content }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: 340)
        }
        .ignoresSafeArea()
        .foregroundStyle(.white)
    }
}

private struct BigButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: 0x0B3A44))
                .padding(.horizontal, 44).frame(minHeight: 52)
                .background(Color(hex: 0xEAFCFF), in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
    }
}

private struct TextButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.8)).frame(minHeight: 44).padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }
}

private struct StarRow: View {
    let count: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.25) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(i < count ? Color(hex: Palette.accent) : .white.opacity(0.3))
            }
        }
    }
}

private struct LevelsPanel: View {
    let model: GameModel
    private let cols = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12), count: 3)
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(0.9)
            Color(red: 0.02, green: 0.13, blue: 0.16).opacity(0.45)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Button { withAnimation(.easeOut(duration: 0.3)) { model.phase = .title } } label: {
                            Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("返回")
                        Text("闯关").font(.system(size: 28, weight: .semibold, design: .rounded))
                        Spacer()
                        Label("\(model.totalStars) / \(Chapters.all.count * 3)", systemImage: "star.fill")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(hex: Palette.accent))
                    }
                    ForEach(Chapters.names.indices, id: \.self) { ch in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("第 \(ch + 1) 章 · \(Chapters.names[ch])")
                                .font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(dim)
                            LazyVGrid(columns: cols, spacing: 12) {
                                ForEach(Chapters.all.filter { $0.id / 6 == ch }, id: \.id) { lv in
                                    LevelCell(model: model, spec: lv)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
        }
        .foregroundStyle(.white)
    }
}

private struct LevelCell: View {
    let model: GameModel
    let spec: LevelSpec
    var body: some View {
        let open = model.unlocked(spec.id)
        Button {
            if open { withAnimation(.easeOut(duration: 0.3)) { model.startLevel(spec.id) } }
        } label: {
            VStack(spacing: 6) {
                if open {
                    Text("\(spec.id + 1)").font(.system(size: 26, weight: .semibold, design: .rounded))
                    Text(spec.title).font(.system(size: 12, design: .rounded)).foregroundStyle(dim).lineLimit(1)
                    StarRow(count: model.stars[spec.id], size: 11)
                } else {
                    Image(systemName: "lock.fill").font(.system(size: 20)).foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(.white.opacity(open ? 0.1 : 0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!open)
    }
}

private struct WonPanel: View {
    let model: GameModel
    var body: some View {
        Panel {
            Text("过关！").font(.system(size: 48, weight: .semibold, design: .rounded))
            StarRow(count: model.lastStars, size: 34)
            if let c = model.current {
                Text("第 \(c.id + 1) 关 · \(c.title)").font(.system(size: 17, design: .rounded)).foregroundStyle(dim)
            }
            if model.lastStars < 3 {
                Text(model.current?.taps != nil ? "少用几次水波，就能拿更多星" : "分数更高、池塘更空，就能拿更多星")
                    .font(.system(size: 14, design: .rounded)).foregroundStyle(dim)
            }
            if model.hasNext {
                BigButton(title: "下一关") { withAnimation(.easeOut(duration: 0.3)) { model.nextLevel() } }
            } else {
                Text("全部通关了！").font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: Palette.accent)).padding(.top, 8)
            }
            HStack {
                TextButton(title: "再玩一次") { withAnimation(.easeOut(duration: 0.3)) { model.retry() } }
                TextButton(title: "选关") { withAnimation(.easeOut(duration: 0.3)) { model.phase = .levels } }
            }
        }
    }
}

private struct LostPanel: View {
    let model: GameModel
    var body: some View {
        Panel {
            Text(model.loseReason).font(.system(size: 34, weight: .semibold, design: .rounded))
            if let c = model.current {
                Text("第 \(c.id + 1) 关 · \(c.goalText)").font(.system(size: 17, design: .rounded)).foregroundStyle(dim)
            }
            BigButton(title: "再试一次") { withAnimation(.easeOut(duration: 0.3)) { model.retry() } }
            TextButton(title: "选关") { withAnimation(.easeOut(duration: 0.3)) { model.phase = .levels } }
        }
    }
}

private struct MissionList: View {
    let missions: [Mission]
    let done: Set<Int>
    var size: CGFloat = 16
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.45) {
            ForEach(missions, id: \.id) { m in
                let ok = done.contains(m.id)
                HStack(spacing: 8) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(ok ? Color(hex: Palette.accent) : .white.opacity(0.45))
                    Text(m.text)
                        .strikethrough(ok, color: .white.opacity(0.5))
                        .foregroundStyle(ok ? .white.opacity(0.55) : .white.opacity(0.85))
                }
                .font(.system(size: size, weight: .medium, design: .rounded))
            }
        }
    }
}

private struct TitlePanel: View {
    let model: GameModel
    var body: some View {
        Panel {
            Text("涟漪").font(.system(size: 64, weight: .semibold, design: .rounded)).tracking(6)
            Group {
                Text("点一下水面，激起一圈水波。\n水波会把水滴**推开**。")
                Text("让**同色**水滴撞在一起，\n就会合成更大的一颗。")
            }
            .font(.system(size: 17, design: .rounded)).foregroundStyle(dim)
            Text("按住久一点，水波更大。别让池塘挤满。\n彩虹滴碰到谁，谁就升一级。\n漩涡出现时点它一下，把周围的水滴卷到一起。").font(.system(size: 14, design: .rounded)).foregroundStyle(dim)
            VStack(spacing: 6) {
                Dots(upTo: Palette.colors.count - 1, lit: model.collected)
                Text("已收集 \(model.collected + 1) / \(Palette.colors.count) 种颜色").font(.system(size: 13, design: .rounded)).foregroundStyle(dim)
            }
            .padding(.top, 4)
            if !model.board.missions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("本局任务 · 已完成 \(model.board.totalDone) 个").font(.system(size: 13, design: .rounded)).foregroundStyle(dim)
                    MissionList(missions: model.board.missions, done: [])
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            BigButton(title: "开始") { withAnimation(.easeOut(duration: 0.3)) { model.start() } }
        }
    }
}

private struct OverPanel: View {
    let model: GameModel
    var body: some View {
        Panel {
            Text("池塘满了").font(.system(size: 17, design: .rounded)).foregroundStyle(dim)
            Text("\(model.score)").font(.system(size: 72, weight: .semibold, design: .rounded))
            Text(model.newRecord ? "新纪录！" : "最高 \(model.best)")
                .font(.system(size: 17, design: .rounded))
                .foregroundStyle(model.newRecord ? Color(hex: Palette.accent) : dim)
            HStack(spacing: 10) {
                Text("合到了").font(.system(size: 14, design: .rounded)).foregroundStyle(dim)
                Dots(upTo: model.maxLevel)
            }
            Text("颜色收集 \(model.collected + 1) / \(Palette.colors.count)").font(.system(size: 13, design: .rounded)).foregroundStyle(dim)
            if !model.lastMissions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.lastCompleted.isEmpty ? "这局的任务" : "完成了 \(model.lastCompleted.count) 个任务，下一局换新的")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(dim)
                    MissionList(missions: model.lastMissions, done: model.lastCompleted)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            BigButton(title: "再来一局") { withAnimation(.easeOut(duration: 0.3)) { model.start() } }
            TextButton(title: "回首页") { withAnimation(.easeOut(duration: 0.3)) { model.phase = .title } }
        }
    }
}
