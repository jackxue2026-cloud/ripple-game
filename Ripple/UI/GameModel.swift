import SwiftUI
import Observation

/// 把纯逻辑的 Pond 接到界面、声音和震动上。
@Observable
final class GameModel {
    enum Phase { case title, levels, playing, over, won, lost }

    var phase: Phase = .title
    var score = 0
    var best = UserDefaults.standard.integer(forKey: "ripple.best")
    var maxLevel = 0
    /// 历史上合到过的最高级（颜色收集），跨局保存
    var collected = UserDefaults.standard.object(forKey: "ripple.collected") as? Int ?? 0
    var banner: String?
    var bannerScale = 1.0
    /// 每局 3 个小任务（跨局保存）
    var board: MissionBoard = {
        let d = UserDefaults.standard
        guard let a = d.array(forKey: "ripple.missions") as? [Int] else { return .fresh }
        return MissionBoard(active: a, next: d.integer(forKey: "ripple.missionNext"))
    }()
    /// 上一局挂着的任务和其中完成了哪些（结束页用）
    var lastMissions: [Mission] = []
    var lastCompleted: Set<Int> = []
    var newRecord = false
    var muted = UserDefaults.standard.bool(forKey: "ripple.muted") {
        didSet { synth.muted = muted; UserDefaults.standard.set(muted, forKey: "ripple.muted") }
    }

    // 闯关
    /// 每关拿到的最多星数（0 = 没过）
    var stars: [Int] = {
        let saved = UserDefaults.standard.array(forKey: "ripple.stars") as? [Int] ?? []
        return (0..<Chapters.all.count).map { $0 < saved.count ? saved[$0] : 0 }
    }()
    var current: LevelSpec?
    var lastStars = 0
    var loseReason = ""
    var goalLine = ""        // 「合出 1 颗「光」  0/1」
    var limitLine = ""       // 「水波 5」或「0:32」

    var totalStars: Int { stars.reduce(0, +) }
    func unlocked(_ i: Int) -> Bool { i == 0 || stars[i - 1] > 0 }
    var hasNext: Bool { (current?.id ?? -1) + 1 < Chapters.all.count }

    let pond = Pond()
    let synth = Synth()
    let haptics = Haptics()
    @ObservationIgnored private var work = MissionBoard.fresh   // 局中在画布里更新，再异步同步到 board
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var bannerToken = 0
    @ObservationIgnored var hold: (x: Double, y: Double, start: Date)?

    init() { synth.muted = muted }

    /// 无尽模式
    func start() {
        current = nil
        begin()
    }

    func startLevel(_ i: Int) {
        guard i >= 0, i < Chapters.all.count else { return }
        current = Chapters.all[i]
        begin()
    }

    /// 中途退出：停下这一局，回到选关或首页
    func quit() {
        if current == nil && pond.running { settleMissions() }
        pond.stop(); hold = nil; banner = nil
        phase = current == nil ? .title : .levels
    }

    func nextLevel() { startLevel((current?.id ?? -1) + 1) }
    func retry() { if let c = current { startLevel(c.id) } else { start() } }

    private func begin() {
        synth.resume(); haptics.prepare()
        pond.start(level: current)
        score = 0; maxLevel = 0; newRecord = false; banner = nil
        goalLine = ""; limitLine = ""
        board.completedThisRun = []
        work = board
        updateLines()
        phase = .playing
        if let c = current { flash(c.goalText) }
    }

    /// 每帧在画布里调用。只在数值变化时才改可观察属性，并推迟到下一轮，避免在绘制中改状态。
    func frame(at date: Date) {
        let dt = min(0.05, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        pond.update(dt)
        let events = pond.events
        pond.events.removeAll()
        var newScore: Int?, newMax: Int?, show: String?, ended = false, newCollect: Int?, scale = 1.0
        var won: Int?, lost: String?
        for e in events {
            switch e {
            case .spawn: synth.spawn()
            case .ripple(let s): synth.ripple(s); haptics.ripple(s)
            case .denied: synth.denied(); haptics.denied()
            case .wildSpawn: synth.wildSpawn()
            case .vortexSpawn: synth.vortexSpawn(); if show == nil { show = "漩涡出现了！点它" }
            case .vortexStart: synth.vortexStart(); haptics.vortexStart()
            case .vortexEnd: haptics.ripple(0.6)
            case .vortexFade: break
            case .wildUse: synth.wildUse(); haptics.merge(level: 6, combo: 1)
            case .merge(let l, let c):
                synth.merge(level: l, combo: c); haptics.merge(level: l, combo: c)
                if c >= 3 { show = "连击 ×\(c)"; scale = min(1.7, 0.9 + Double(c) * 0.06) }
                if l < Palette.names.count && l > collected && l > (newCollect ?? 0) { newCollect = l }
            case .moon: synth.moon(); haptics.moon()
            case .bump(let v): synth.bump(v); haptics.bump(v)
            case .newLevel(let l): if show == nil && current == nil { show = "本局新颜色：\(Palette.names[l])" }
            case .over: synth.over(); haptics.over(); ended = true
            case .won(let s): synth.moon(); haptics.moon(); won = s
            case .lost(let r): synth.over(); haptics.over(); lost = r
            }
        }
        if pond.maxLevel != maxLevel { newMax = pond.maxLevel }
        if let n = newCollect {
            // 第一次合出这个颜色：比连击更重要，覆盖提示
            show = "第一次合出「\(Palette.names[n])」！"
            synth.moon(); haptics.moon()
        }
        // 任务
        var missionsChanged = false
        if current == nil && pond.running {
            for m in work.check(pond.stats) {
                pond.addBonus(m.bonus)
                show = "任务完成：\(m.text)  +\(m.bonus)"; scale = 1
                synth.wildUse(); haptics.moon()
                missionsChanged = true
            }
        }
        if pond.score != score { newScore = pond.score }
        let (g, l) = lines()
        let linesChanged = g != goalLine || l != limitLine
        guard newScore != nil || newMax != nil || show != nil || ended || newCollect != nil
                || won != nil || lost != nil || linesChanged || missionsChanged else { return }
        let finalScore = pond.score
        let boardNow = work
        DispatchQueue.main.async { [self] in
            if let s = newScore { score = s }
            if let m = newMax { maxLevel = m }
            if linesChanged { goalLine = g; limitLine = l }
            if let n = newCollect, n > collected { collected = n; UserDefaults.standard.set(n, forKey: "ripple.collected") }
            if missionsChanged { board = boardNow }
            if let s = show { bannerScale = scale; flash(s) }
            if ended { finish(finalScore) }
            if let s = won { finishLevel(stars: s) }
            if let r = lost { loseReason = r; after { self.phase = .lost } }
        }
    }

    private func lines() -> (String, String) {
        guard let c = current else { return ("", "") }
        let (done, need) = pond.goalProgress
        let goal: String
        switch c.goal {
        case .survive: goal = c.goalText
        default: goal = "\(c.goalText)  \(done)/\(need)"
        }
        var limit = ""
        if let t = pond.tapsLeft { limit = "水波 \(t)" }
        if let s = pond.timeLeft {
            let n = Int(s.rounded(.up))
            limit = String(format: "%d:%02d", n / 60, n % 60)
        }
        return (goal, limit)
    }

    private func updateLines() { (goalLine, limitLine) = lines() }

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
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
            if token == bannerToken { withAnimation(.easeOut(duration: 0.3)) { banner = nil } }
        }
    }

    private func after(_ change: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation(.easeOut(duration: 0.35)) { change() }
        }
    }

    private func finish(_ final: Int) {
        score = final
        settleMissions()
        if final > best {
            best = final; newRecord = true
            UserDefaults.standard.set(best, forKey: "ripple.best")
        }
        after { self.phase = .over }
    }

    /// 结算任务：记下这局的，再把完成的换成新任务
    private func settleMissions() {
        lastMissions = work.missions
        lastCompleted = work.completedThisRun
        work.endRun()
        board = work
        UserDefaults.standard.set(board.active, forKey: "ripple.missions")
        UserDefaults.standard.set(board.next, forKey: "ripple.missionNext")
    }

    private func finishLevel(stars s: Int) {
        guard let c = current else { return }
        lastStars = s
        if s > stars[c.id] {
            stars[c.id] = s
            UserDefaults.standard.set(stars, forKey: "ripple.stars")
        }
        after { self.phase = .won }
    }
}
