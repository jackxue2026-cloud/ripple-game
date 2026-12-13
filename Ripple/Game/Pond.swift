import Foundation

/// 手感和难度参数都在这里。改数字就能调手感，不用动别处。
enum Tuning {
    static let levels = 9                 // 水滴一共 9 级
    static let fillLimit = 0.40           // 水滴面积占池塘超过这个比例就进入危险
    static let dangerSeconds = 3.2        // 危险持续这么久就结束
    static let maxCharges = 3             // 水波最多存 3 次
    static let chargeTime = 0.5           // 每 0.5 秒回 1 次
    static let holdFull = 0.7             // 按住 0.7 秒水波最大
    static let waterDrag = 1.6            // 水的阻力（越大停得越快）
    static let startDrops = 9
    static let slowmoLevel = 4            // 合出这一级或以上时画面放慢一瞬
    static let slowmoTime = 0.35          // 放慢多久（真实秒）
    static let slowmoRate = 0.35          // 放慢到几倍速
    static let comboWindow = 0.7          // 两次合成间隔小于这个秒数算连击
    static let wildChance = 0.012         // 20 秒后每次出生有 1.2% 是彩虹滴
    static let wildComboReward = 8        // 一串连击达到 8 次，奖励一颗彩虹滴
    // 漩涡道具
    static let vortexFirst = 25.0         // 开局多少秒后才会出现
    static let vortexGap = 30.0...40.0    // 两个漩涡之间隔多久
    static let vortexLife = 12.0          // 没点的话多久后消失
    static let vortexDuration = 2.5       // 点开后转多久
    static let vortexRadius = 150.0       // 卷入范围（u 倍）
    static let vortexPull = 900.0         // 向心力（u 倍，每秒加速度）
    static let vortexSwirl = 500.0        // 旋转力
    /// 合成冲击波：第 l 级合成时推开周围水滴的力度和范围（u 倍）
    static func shockStrength(_ l: Int) -> Double { 120 + 25 * Double(l) }
    static func shockRadius(_ l: Int) -> Double { 70 + 12 * Double(l) }
    /// 第 l 级水滴的半径。u = 屏幕宽 / 375。
    static func radius(_ l: Int, u: Double) -> Double { u * (16 + 5.4 * Double(l)) }
    /// 两次出生之间的秒数，随时间变快。
    static func spawnGap(_ t: Double) -> Double { max(0.5, 1.25 - t * 0.009) }
}

final class Drop {
    let id: Int
    var level: Int
    var x: Double, y: Double
    var vx: Double = 0, vy: Double = 0
    var r: Double          // 当前半径（带出生/合成动画）
    var targetR: Double
    var phase: Double = .random(in: 0..<6)
    var age: Double = 0
    var dead = false
    var wild = false       // 彩虹滴：碰到任何颜色都让它升一级
    var rock = false       // 石头：推不动、不合成
    var vortex = false     // 漩涡道具：能被推着走，点它就开始转
    var hitBy = Set<Int>()
    init(id: Int, level: Int, x: Double, y: Double, r: Double, targetR: Double) {
        self.id = id; self.level = level; self.x = x; self.y = y; self.r = r; self.targetR = targetR
    }
}

struct Wave {
    let id: Int
    let x: Double, y: Double
    var radius: Double = 0
    let maxRadius: Double
    let strength: Double
    let power: Double      // 0…1，按住多久
    var fromMerge = false  // 合成冲击波（不是手指点的）
}

struct Particle {
    var x: Double, y: Double, vx: Double, vy: Double
    var t: Double = 0
    let life: Double
    let level: Int         // 颜色用哪一级，-1 = 白色
    let size: Double
    let ring: Bool         // 圆环特效：vx 当作最大半径用
}

struct FloatText { var x: Double, y: Double; let text: String; var t: Double = 0; let level: Int }

enum PondEvent {
    case spawn
    case ripple(power: Double)
    case denied
    case merge(level: Int, combo: Int)
    case wildSpawn
    case vortexSpawn
    case vortexStart
    case vortexEnd
    case vortexFade
    case wildUse(level: Int)
    case moon
    case bump(speed: Double)
    case newLevel(Int)
    case over
    case won(stars: Int)
    case lost(reason: String)
}

/// 简单的可复现随机数（关卡布局每次一样）
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}

/// 纯逻辑，不依赖 UIKit/SwiftUI，可以在任何平台跑和测试。
final class Pond {
    private(set) var width = 375.0, height = 812.0, u = 1.0
    private(set) var top = 96.0, bottom = 772.0
    private(set) var drops: [Drop] = []
    private(set) var waves: [Wave] = []
    private(set) var particles: [Particle] = []
    private(set) var texts: [FloatText] = []
    private(set) var score = 0
    private(set) var running = false
    private(set) var time = 0.0
    private(set) var danger = 0.0
    private(set) var combo = 0
    private(set) var maxLevel = 0
    private(set) var charges = Tuning.maxCharges
    private(set) var chargeProgress = 0.0
    private(set) var shake = 0.0
    private(set) var flash = 0.0            // 大合成时的全屏闪光（0…1）
    private(set) var slowmo = 0.0           // 慢动作剩余（真实秒）
    private(set) var stats = RunStats()
    /// 正在转的漩涡
    struct Swirl { var x: Double, y: Double, t: Double = 0 }
    private(set) var swirls: [Swirl] = []
    private var vortexTimer = 0.0
    var events: [PondEvent] = []

    // 闯关
    private(set) var level: LevelSpec?      // nil = 无尽模式
    private(set) var tapsUsed = 0
    private(set) var made = [Int](repeating: 0, count: Tuning.levels + 1)   // 每一级合出了几颗
    private var stillTime = 0.0
    var tapsLeft: Int? { level?.taps.map { max(0, $0 - tapsUsed) } }
    var timeLeft: Double? { level?.seconds.map { max(0, $0 - time) } }
    /// 目标进度（已完成, 需要）
    var goalProgress: (Int, Int) {
        guard let g = level?.goal else { return (0, 0) }
        switch g {
        case .make(let l, let c): return (min(c, made[l...].reduce(0, +)), c)
        case .score(let n): return (score, n)
        case .survive: return (Int(time), Int(level?.seconds ?? 0))
        }
    }

    private var nextID = 0
    private var spawnTimer = 0.0
    private var comboTimer = 0.0
    private var wildGiven = false   // 这一串连击是否已经奖励过彩虹滴

    func layout(width: Double, height: Double, top: Double, bottom: Double) {
        guard width > 0, height > 0 else { return }
        let first = drops.isEmpty
        self.width = width; self.height = height
        self.top = top; self.bottom = bottom
        u = min(width, height * 0.62) / 375
        for d in drops where !d.rock && !d.vortex { d.targetR = Tuning.radius(d.level, u: u) }
        if first && !running { seedIdle() }
    }

    /// 标题画面背景里慢慢漂的水滴
    func seedIdle() {
        drops = []
        for _ in 0..<14 {
            let d = make(level: Int.random(in: 0..<5), x: .random(in: 0...width), y: .random(in: top...bottom), born: false)
            d.vx = .random(in: -20...20); d.vy = .random(in: -20...20)
        }
    }

    func start(level spec: LevelSpec? = nil) {
        drops = []; waves = []; particles = []; texts = []; events = []
        score = 0; time = 0; spawnTimer = 0.2; danger = 0; combo = 0; comboTimer = 0; wildGiven = false
        maxLevel = 0; charges = Tuning.maxCharges; chargeProgress = 0; shake = 0
        flash = 0; slowmo = 0; stats = RunStats()
        swirls = []; vortexTimer = Tuning.vortexFirst
        level = spec; tapsUsed = 0; stillTime = 0
        made = [Int](repeating: 0, count: Tuning.levels + 1)
        if let spec {
            setUp(spec)
        } else {
            for _ in 0..<Tuning.startDrops { spawn() }
        }
        for d in drops { d.r = d.targetR }
        events.removeAll()
        running = true
    }

    /// 按关卡摆石头和水滴（同一关每次位置一样）
    private func setUp(_ spec: LevelSpec) {
        var rng = SeededRandom(seed: UInt64(spec.id * 7919 + 17))
        let ph = bottom - top
        for rk in spec.rocks {
            let d = make(level: 0, x: rk.x * width, y: top + rk.y * ph, born: false)
            d.rock = true; d.targetR = u * rk.r; d.r = d.targetR
        }
        let list = spec.drops.map { ($0, false) } + Array(repeating: (0, true), count: spec.wilds)
        for (l, wild) in list {
            let r = Tuning.radius(l, u: u)
            var best = (width / 2, top + ph / 2), bestGap = -Double.infinity
            for _ in 0..<30 {
                let x = r + 12 + rng.next() * max(1, width - 2 * r - 24)
                let y = top + r + 12 + rng.next() * max(1, ph - 2 * r - 24)
                var m = Double.infinity
                for d in drops { m = min(m, hypot(d.x - x, d.y - y) - d.r - r) }
                if m > bestGap { bestGap = m; best = (x, y) }
            }
            let d = make(level: l, x: best.0, y: best.1, born: false)
            d.wild = wild
        }
    }

    /// 任务奖励分
    func addBonus(_ n: Int) { score += n; stats.score = score }

    func stop() { running = false; waves = [] }

    var fill: Double {
        var a = 0.0
        for d in drops where !d.rock && !d.vortex { a += d.r * d.r }
        return a * .pi / (width * max(1, bottom - top))
    }

    /// 手指抬起时调用。held = 按住了多少秒。
    func release(x: Double, y: Double, held: Double) {
        guard running else { return }
        let s = min(1, held / Tuning.holdFull)
        // 点到漩涡：原地开始转，不消耗水波
        if let v = drops.first(where: { $0.vortex && !$0.dead && hypot($0.x - x, $0.y - y) < max($0.r * 1.6, 30 * u) }) {
            v.dead = true
            drops.removeAll { $0.dead }
            swirls.append(Swirl(x: v.x, y: v.y))
            shake = 0.2
            events.append(.vortexStart)
            return
        }
        if let left = tapsLeft, left <= 0 { shake = 0.25; events.append(.denied); return }
        guard charges >= 1 else { shake = 0.25; events.append(.denied); return }
        charges -= 1
        tapsUsed += 1
        nextID += 1
        waves.append(Wave(id: nextID, x: x, y: y, maxRadius: u * (150 + 230 * s), strength: u * (230 + 330 * s), power: s))
        events.append(.ripple(power: s))
    }

    func update(_ dt: Double) {
        if running {
            // 慢动作：按真实时间倒数，游戏时间放慢
            var gdt = dt
            if slowmo > 0 { slowmo -= dt; gdt *= Tuning.slowmoRate }
            if flash > 0 { flash = max(0, flash - dt * 2.5) }
            let n = 2
            for _ in 0..<n { step(gdt / Double(n)) }
            stats.score = score; stats.maxLevel = maxLevel; stats.time = time
        } else {
            for d in drops {
                d.phase += dt
                d.r += (d.targetR - d.r) * min(1, dt * 12)
                d.x += d.vx * dt; d.y += d.vy * dt
                if d.x < d.r || d.x > width - d.r { d.vx *= -1; d.x = min(max(d.x, d.r), width - d.r) }
                if d.y < top + d.r || d.y > bottom - d.r { d.vy *= -1; d.y = min(max(d.y, top + d.r), bottom - d.r) }
            }
            tickEffects(dt)
        }
    }

    // MARK: - 内部

    @discardableResult
    private func make(level: Int, x: Double, y: Double, born: Bool) -> Drop {
        nextID += 1
        let tr = Tuning.radius(level, u: u)
        let d = Drop(id: nextID, level: level, x: x, y: y, r: born ? 0 : tr, targetR: tr)
        drops.append(d)
        return d
    }

    private func spawn(forceWild: Bool = false) {
        let p = Double.random(in: 0..<1)
        let cap = time > 40 ? 3 : 2
        var l = p < 0.55 ? 0 : (p < 0.85 ? 1 : min(2, cap - 1))
        if cap > 2 && p > 0.96 { l += 1 }
        let r = Tuning.radius(l, u: u)
        var best = (width / 2, (top + bottom) / 2), bestGap = -Double.infinity
        for _ in 0..<14 {
            let x = Double.random(in: (r + 8)...max(r + 9, width - r - 8))
            let y = Double.random(in: (top + r + 8)...max(top + r + 9, bottom - r - 8))
            var m = Double.infinity
            for d in drops { m = min(m, hypot(d.x - x, d.y - y) - d.r - r) }
            if m > bestGap { bestGap = m; best = (x, y) }
        }
        let wild = forceWild || (time > 20 && Double.random(in: 0..<1) < Tuning.wildChance)
        let d = make(level: wild ? 0 : l, x: best.0, y: best.1, born: true)
        d.wild = wild
        particles.append(Particle(x: best.0, y: best.1, vx: d.targetR * 2.2, vy: 0, life: 0.45, level: wild ? -1 : l, size: 0, ring: true))
        events.append(wild ? .wildSpawn : .spawn)
    }

    private func spawnVortex() {
        let r = 20 * u
        var best = (width / 2, (top + bottom) / 2), bestGap = -Double.infinity
        for _ in 0..<14 {
            let x = Double.random(in: (r + 30)...max(r + 31, width - r - 30))
            let y = Double.random(in: (top + r + 30)...max(top + r + 31, bottom - r - 30))
            var m = Double.infinity
            for d in drops { m = min(m, hypot(d.x - x, d.y - y) - d.r - r) }
            if m > bestGap { bestGap = m; best = (x, y) }
        }
        let d = make(level: 0, x: best.0, y: best.1, born: true)
        d.vortex = true; d.targetR = r
        particles.append(Particle(x: best.0, y: best.1, vx: r * 2.5, vy: 0, life: 0.6, level: -1, size: 0, ring: true))
        events.append(.vortexSpawn)
    }

    private func step(_ dt: Double) {
        time += dt
        // 水波充能
        if charges < Tuning.maxCharges {
            chargeProgress += dt / Tuning.chargeTime
            if chargeProgress >= 1 { chargeProgress = 0; charges += 1 }
        } else { chargeProgress = 0 }

        // 出生
        if level == nil || level?.spawn == true { spawnTimer -= dt }
        if spawnTimer <= 0 {
            spawn()
            if time > 50 && Double.random(in: 0..<1) < min(0.5, (time - 50) / 120) { spawn() }
            spawnTimer = Tuning.spawnGap(time) * (level?.spawnSpeed ?? 1) * .random(in: 0.8...1.2)
        }

        // 漩涡道具：隔一段时间冒一个；没人点就慢慢消失
        if level == nil {
            vortexTimer -= dt
            if vortexTimer <= 0 && !drops.contains(where: { $0.vortex }) && swirls.isEmpty {
                spawnVortex()
                vortexTimer = .random(in: Tuning.vortexGap)
            }
        }
        for d in drops where d.vortex && d.age > Tuning.vortexLife {
            d.targetR = 0
            if d.r < 1 { d.dead = true; events.append(.vortexFade) }
        }
        // 正在转的漩涡：把范围内的水滴往中心卷，带一点旋转
        for k in swirls.indices {
            swirls[k].t += dt
            let sw = swirls[k], R = Tuning.vortexRadius * u
            let ramp = min(1, sw.t / 0.3) * (sw.t > Tuning.vortexDuration - 0.4 ? max(0, (Tuning.vortexDuration - sw.t) / 0.4) : 1)
            for d in drops where !d.rock && !d.vortex {
                let dx = sw.x - d.x, dy = sw.y - d.y
                let dist = max(1, hypot(dx, dy))
                if dist > R { continue }
                let f = (1 - dist / R) * ramp
                let nx = dx / dist, ny = dy / dist
                d.vx += (nx * Tuning.vortexPull - ny * Tuning.vortexSwirl) * u * f * dt
                d.vy += (ny * Tuning.vortexPull + nx * Tuning.vortexSwirl) * u * f * dt
                d.vx *= 1 - 0.8 * f * dt; d.vy *= 1 - 0.8 * f * dt
            }
        }
        for sw in swirls where sw.t >= Tuning.vortexDuration {
            // 结束时轻轻往外推一圈，免得水滴卡成一团
            nextID += 1
            var w = Wave(id: nextID, x: sw.x, y: sw.y, maxRadius: u * 120, strength: u * 140, power: 0)
            w.fromMerge = true
            waves.append(w)
            events.append(.vortexEnd)
        }
        swirls.removeAll { $0.t >= Tuning.vortexDuration }

        // 水波推水滴：波前扫过时给一次冲量，越近越大
        for i in waves.indices {
            waves[i].radius += dt * u * (520 + 220 * waves[i].power)
            let w = waves[i]
            for d in drops where !d.rock && !d.hitBy.contains(w.id) {
                let dx = d.x - w.x, dy = d.y - w.y
                let dist = max(0.01, hypot(dx, dy))
                if dist - d.r <= w.radius {
                    d.hitBy.insert(w.id)
                    let f = max(0, 1 - dist / w.maxRadius)
                    if f <= 0 { continue }
                    let k = w.strength * f * f * (1.35 - Double(d.level) * 0.05)
                    d.vx += dx / dist * k; d.vy += dy / dist * k
                }
            }
        }
        waves.removeAll { $0.radius >= $0.maxRadius * 1.15 }

        // 移动 + 碰墙
        let drag = exp(-Tuning.waterDrag * dt)
        for d in drops {
            d.age += dt; d.phase += dt
            if d.rock { continue }
            d.r += (d.targetR - d.r) * min(1, dt * 12)
            d.vx *= drag; d.vy *= drag
            d.vx += sin(d.phase * 0.7 + d.y * 0.01) * u * 3 * dt
            d.vy += cos(d.phase * 0.6 + d.x * 0.01) * u * 3 * dt
            d.x += d.vx * dt; d.y += d.vy * dt
            if d.x < d.r { d.x = d.r; d.vx = abs(d.vx) * 0.6 }
            if d.x > width - d.r { d.x = width - d.r; d.vx = -abs(d.vx) * 0.6 }
            if d.y < top + d.r { d.y = top + d.r; d.vy = abs(d.vy) * 0.6 }
            if d.y > bottom - d.r { d.y = bottom - d.r; d.vy = -abs(d.vy) * 0.6 }
        }

        // 相碰：同色合成，异色弹开
        var i = 0
        while i < drops.count {
            let a = drops[i]
            if a.dead { i += 1; continue }
            var j = i + 1
            while j < drops.count {
                let b = drops[j]
                if b.dead { j += 1; continue }
                let dx = b.x - a.x, dy = b.y - a.y
                let dist = max(0.01, hypot(dx, dy))
                let overlap = a.r + b.r - dist
                if overlap > 0 && (a.rock || b.rock || a.vortex || b.vortex) && !(a.rock || b.rock) {
                    // 漩涡道具和水滴只弹开，不合成
                    let nx = dx / dist, ny = dy / dist
                    let ma = a.r * a.r, mb = b.r * b.r, tot = ma + mb
                    a.x -= nx * overlap * mb / tot; a.y -= ny * overlap * mb / tot
                    b.x += nx * overlap * ma / tot; b.y += ny * overlap * ma / tot
                    let rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
                    if rv < 0 {
                        let imp = -1.7 * rv / tot
                        a.vx -= imp * mb * nx; a.vy -= imp * mb * ny
                        b.vx += imp * ma * nx; b.vy += imp * ma * ny
                    }
                } else if overlap > 0 && (a.rock || b.rock) {
                    if !(a.rock && b.rock) {
                        // 石头不动：只把水滴推出去并反弹
                        let (m, sign) = a.rock ? (b, 1.0) : (a, -1.0)
                        let nx = dx / dist * sign, ny = dy / dist * sign
                        m.x += nx * overlap; m.y += ny * overlap
                        let vn = m.vx * nx + m.vy * ny
                        if vn < 0 {
                            m.vx -= 1.6 * vn * nx; m.vy -= 1.6 * vn * ny
                            if -vn > 60 { events.append(.bump(speed: -vn)) }
                        }
                    }
                } else if overlap > 0 {
                    if a.age > 0.25 && b.age > 0.25 {
                        if a.wild != b.wild { upgrade(a.wild ? b : a, wild: a.wild ? a : b); break }
                        if !a.wild && a.level == b.level { merge(a, b); break }
                    }
                    let nx = dx / dist, ny = dy / dist
                    let ma = a.r * a.r, mb = b.r * b.r, tot = ma + mb
                    a.x -= nx * overlap * mb / tot; a.y -= ny * overlap * mb / tot
                    b.x += nx * overlap * ma / tot; b.y += ny * overlap * ma / tot
                    let rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
                    if rv < 0 {
                        let imp = -1.7 * rv / tot
                        a.vx -= imp * mb * nx; a.vy -= imp * mb * ny
                        b.vx += imp * ma * nx; b.vy += imp * ma * ny
                        if -rv > 60 { events.append(.bump(speed: -rv)) }
                    }
                }
                j += 1
            }
            i += 1
        }
        drops.removeAll { $0.dead }

        tickEffects(dt)

        comboTimer -= dt
        if comboTimer <= 0 { combo = 0; wildGiven = false }
        if combo >= Tuning.wildComboReward && !wildGiven { wildGiven = true; spawn(forceWild: true) }

        // 危险判定（只在会冒新水滴的模式里）
        if level == nil || level?.spawn == true {
            if fill > Tuning.fillLimit { danger += dt } else { danger = max(0, danger - dt * 2) }
            if danger > Tuning.dangerSeconds {
                running = false
                events.append(level == nil ? .over : .lost(reason: "池塘满了"))
            }
        }
        if running, let spec = level { judge(spec, dt) }
        if shake > 0 { shake -= dt }
    }

    /// 闯关：判断过关或失败
    private func judge(_ spec: LevelSpec, _ dt: Double) {
        let (done, need) = goalProgress
        if spec.goal == .survive {
            if let s = spec.seconds, time >= s { win(spec) }
            return
        }
        if case .score(let target) = spec.goal {
            // 得分关：打满时间，按最后得分给星
            if let s = spec.seconds, time >= s { if score >= target { win(spec) } else { lose("分数不够") } }
            return
        }
        if done >= need { win(spec); return }
        if let s = spec.seconds, time >= s { lose("时间到了"); return }
        if let left = tapsLeft, left <= 0, waves.isEmpty {
            // 水波用完，等水滴都停下来再判输（最后一下可能还在滑）
            let moving = drops.contains { !$0.rock && hypot($0.vx, $0.vy) > 12 * u }
            stillTime = moving ? 0 : stillTime + dt
            if stillTime > 0.6 { lose("水波用完了") }
        }
    }

    private func win(_ spec: LevelSpec) {
        running = false
        var left = 1.0
        if spec.goal == .survive {
            left = 1 - fill / Tuning.fillLimit
        } else if case .score(let target) = spec.goal {
            let k = Double(score) / Double(target)
            left = k >= 2 ? 1 : (k >= 1.5 ? 0.3 : 0)
        } else if let t = spec.taps {
            left = Double(t - tapsUsed) / Double(t)
        } else if let s = spec.seconds {
            left = (s - time) / s
        }
        let stars = left >= 0.45 ? 3 : (left >= 0.2 ? 2 : 1)
        events.append(.won(stars: stars))
    }

    private func lose(_ why: String) { running = false; events.append(.lost(reason: why)) }

    private func tickEffects(_ dt: Double) {
        for k in particles.indices {
            particles[k].t += dt
            if !particles[k].ring {
                particles[k].x += particles[k].vx * dt; particles[k].y += particles[k].vy * dt
                particles[k].vx *= 0.94; particles[k].vy *= 0.94
            }
        }
        particles.removeAll { $0.t >= $0.life }
        for k in texts.indices { texts[k].t += dt; texts[k].y -= dt * 40 }
        texts.removeAll { $0.t >= 0.9 }
    }

    /// 彩虹滴碰到普通水滴：普通水滴原地升一级
    private func upgrade(_ target: Drop, wild: Drop) {
        wild.dead = true; target.dead = true
        burst(x: wild.x, y: wild.y, level: -1, count: 14)
        events.append(.wildUse(level: target.level + 1))
        stats.wildUses += 1
        produce(level: target.level + 1, from: target.level, x: target.x, y: target.y, vx: target.vx, vy: target.vy, r: target.r)
    }

    private func merge(_ a: Drop, _ b: Drop) {
        a.dead = true; b.dead = true
        let ma = a.r * a.r, mb = b.r * b.r
        let x = (a.x * ma + b.x * mb) / (ma + mb), y = (a.y * ma + b.y * mb) / (ma + mb)
        produce(level: a.level + 1, from: a.level, x: x, y: y, vx: (a.vx + b.vx) / 2, vy: (a.vy + b.vy) / 2, r: max(a.r, b.r))
    }

    /// 在 (x, y) 生出第 l 级水滴（或两颗最高级相消），计分、冲击波、特效
    private func produce(level l: Int, from: Int, x: Double, y: Double, vx: Double, vy: Double, r: Double) {
        combo += 1; comboTimer = Tuning.comboWindow
        stats.merges += 1; stats.bestCombo = max(stats.bestCombo, combo)
        if l >= Tuning.slowmoLevel { slowmo = Tuning.slowmoTime; flash = min(1, 0.35 + Double(l - Tuning.slowmoLevel) * 0.15) }
        made[min(l, Tuning.levels)] += 1
        let pts = (1 << l) * max(1, combo)
        burst(x: x, y: y, level: from, count: 10 + l * 2 + (l >= Tuning.slowmoLevel ? 20 : 0))
        if l >= Tuning.levels {
            // 两颗最高级相碰：一起消失，大奖励
            score += pts * 4; shake = 0.4
            particles.append(Particle(x: x, y: y, vx: u * 260, vy: 0, life: 0.9, level: -1, size: 0, ring: true))
            texts.append(FloatText(x: x, y: y, text: "+\(pts * 4)", level: -1))
            events.append(.moon)
        } else {
            let d = make(level: l, x: x, y: y, born: false)
            d.vx = vx; d.vy = vy
            d.r = r; d.age = 0.1
            // 冲击波：把周围水滴推开，可能撞出连锁合成
            nextID += 1
            var w = Wave(id: nextID, x: x, y: y, maxRadius: u * Tuning.shockRadius(l), strength: u * Tuning.shockStrength(l), power: 0)
            w.fromMerge = true
            waves.append(w)
            d.hitBy.insert(w.id)
            score += pts
            events.append(.merge(level: l, combo: combo))
            if l > maxLevel { maxLevel = l; if l >= 4 { events.append(.newLevel(l)) } }
            if l == 7 { events.append(.moon) }
            texts.append(FloatText(x: x, y: y - d.targetR, text: "+\(pts)", level: l))
        }
    }

    private func burst(x: Double, y: Double, level: Int, count: Int) {
        for _ in 0..<count {
            let ang = Double.random(in: 0..<(2 * .pi)), sp = u * .random(in: 60...240)
            particles.append(Particle(x: x, y: y, vx: cos(ang) * sp, vy: sin(ang) * sp,
                                      life: .random(in: 0.5...0.9), level: level, size: u * .random(in: 2...5), ring: false))
        }
        particles.append(Particle(x: x, y: y, vx: u * 70, vy: 0, life: 0.5, level: level, size: 0, ring: true))
    }
}
