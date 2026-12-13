import SwiftUI
import Observation

/// 把纯逻辑的 Pond 接到界面、声音和震动上。
@Observable
final class GameModel {
    enum Phase { case title, playing, over }

    var phase: Phase = .title
    var score = 0
    var best = UserDefaults.standard.integer(forKey: "ripple.best")
    var maxLevel = 0
    /// 历史上合到过的最高级（颜色收集），跨局保存
    var collected = UserDefaults.standard.object(forKey: "ripple.collected") as? Int ?? 0
    var banner: String?
    var newRecord = false
    var muted = UserDefaults.standard.bool(forKey: "ripple.muted") {
        didSet { synth.muted = muted; UserDefaults.standard.set(muted, forKey: "ripple.muted") }
    }

    let pond = Pond()
    let synth = Synth()
    let haptics = Haptics()
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var bannerToken = 0
    @ObservationIgnored var hold: (x: Double, y: Double, start: Date)?

    init() { synth.muted = muted }

    func start() {
        synth.resume(); haptics.prepare()
        pond.start()
        score = 0; maxLevel = 0; newRecord = false; banner = nil
        phase = .playing
    }

    /// 每帧在画布里调用。只在数值变化时才改可观察属性，并推迟到下一轮，避免在绘制中改状态。
    func frame(at date: Date) {
        let dt = min(0.05, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        pond.update(dt)
        let events = pond.events
        pond.events.removeAll()
        var newScore: Int?, newMax: Int?, show: String?, ended = false, newCollect: Int?
        for e in events {
            switch e {
            case .spawn: synth.spawn()
            case .ripple(let s): synth.ripple(s); haptics.ripple(s)
            case .denied: synth.denied(); haptics.denied()
            case .wildSpawn: synth.wildSpawn()
            case .wildUse: synth.wildUse(); haptics.merge(level: 6, combo: 1)
            case .merge(let l, let c):
                synth.merge(level: l, combo: c); haptics.merge(level: l, combo: c)
                if c >= 3 { show = "连击 ×\(c)" }
                if l < Palette.names.count && l > collected && l > (newCollect ?? 0) { newCollect = l }
            case .moon: synth.moon(); haptics.moon()
            case .bump(let v): synth.bump(v); haptics.bump(v)
            case .newLevel(let l): if show == nil { show = "本局新颜色：\(Palette.names[l])" }
            case .over: synth.over(); haptics.over(); ended = true
            }
        }
        if pond.score != score { newScore = pond.score }
        if pond.maxLevel != maxLevel { newMax = pond.maxLevel }
        if let n = newCollect {
            // 第一次合出这个颜色：比连击更重要，覆盖提示
            show = "第一次合出「\(Palette.names[n])」！"
            synth.moon(); haptics.moon()
        }
        guard newScore != nil || newMax != nil || show != nil || ended || newCollect != nil else { return }
        let finalScore = pond.score
        DispatchQueue.main.async { [self] in
            if let s = newScore { score = s }
            if let m = newMax { maxLevel = m }
            if let n = newCollect, n > collected { collected = n; UserDefaults.standard.set(n, forKey: "ripple.collected") }
            if let s = show { flash(s) }
            if ended { finish(finalScore) }
        }
    }

    func touchDown(_ p: CGPoint) {
        guard phase == .playing else { return }
        if hold == nil { hold = (Double(p.x), Double(p.y), Date()) } else { hold?.x = Double(p.x); hold?.y = Double(p.y) }
    }

    func touchUp(_ p: CGPoint) {
        guard let h = hold else { return }
        hold = nil
        pond.release(x: Double(p.x), y: Double(p.y), held: Date().timeIntervalSince(h.start))
    }

    private func flash(_ text: String) {
        bannerToken += 1
        let token = bannerToken
        withAnimation(.spring(duration: 0.25)) { banner = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
            if token == bannerToken { withAnimation(.easeOut(duration: 0.3)) { banner = nil } }
        }
    }

    private func finish(_ final: Int) {
        score = final
        if final > best {
            best = final; newRecord = true
            UserDefaults.standard.set(best, forKey: "ripple.best")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            withAnimation(.easeOut(duration: 0.35)) { phase = .over }
        }
    }
}
