// 自动闯关：用一个简单的「把水滴推向同色伙伴」策略，每关试 30 次，看过关率和星数。
// swiftc -O Ripple/Game/*.swift tools/level_sim/main.swift -o /tmp/level_sim && /tmp/level_sim
import Foundation

func botTap(_ p: Pond) -> (Double, Double, Double)? {
    let ds = p.drops.filter { !$0.rock }
    var best: (Drop, Drop, Double)? = nil
    for a in ds {
        for b in ds where b !== a {
            let ok = a.wild ? !b.wild : (!b.wild && a.level == b.level) || b.wild
            if !ok { continue }
            let d = hypot(a.x - b.x, a.y - b.y)
            if best == nil || d < best!.2 { best = (a, b, d) }
        }
    }
    guard let (a, b, d) = best else {
        let r = ds.randomElement()
        return r.map { ($0.x + .random(in: -30...30), $0.y + .random(in: -30...30), 0.1) }
    }
    // 站在 a 的背面点水，把 a 推向 b
    let nx = (a.x - b.x) / max(d, 1), ny = (a.y - b.y) / max(d, 1)
    let off = a.r + 18 * p.u + .random(in: -6...6)
    let hold = min(0.7, d / (600 * p.u)) + .random(in: 0...0.1)
    return (a.x + nx * off, a.y + ny * off, hold)
}

for spec in Chapters.all {
    var wins = 0, stars = [0, 0, 0, 0]
    var reasons: [String: Int] = [:]
    var used: [Int] = [], scores: [Int] = []
    for _ in 0..<30 {
        let p = Pond(); p.layout(width: 430, height: 932, top: 140, bottom: 880); p.start(level: spec)
        var t = 0.0, next = 0.6, result: PondEvent? = nil
        while p.running && t < 200 {
            p.update(1.0 / 60); t += 1.0 / 60
            // 等水滴差不多停了再点（像人一样）
            let moving = p.drops.contains { hypot($0.vx, $0.vy) > 40 * p.u }
            if t >= next && (!moving || spec.spawn) {
                if let (x, y, h) = botTap(p) { p.release(x: x, y: y, held: h) }
                next = t + (spec.spawn ? 0.45 : 0.9)
            }
            for e in p.events { if case .won = e { result = e }; if case .lost = e { result = e } }
            p.events.removeAll()
        }
        used.append(p.tapsUsed); scores.append(p.score)
        switch result {
        case .won(let s): wins += 1; stars[s] += 1
        case .lost(let r): reasons[r, default: 0] += 1
        default: reasons["超时", default: 0] += 1
        }
    }
    print(String(format: "%2d %-8@ %@  过关 %2d/30  星 %@  失败 %@  用水波 %@  分 %@", spec.id + 1, spec.title as NSString, spec.goalText as NSString, wins, "\(stars[1...])", "\(reasons)", "\(used.sorted()[7])/\(used.sorted()[15])/\(used.sorted()[22])", "\(scores.sorted()[15])"))
}
