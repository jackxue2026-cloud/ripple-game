import Foundation

/// 每局的小任务。一共 60 个，按难度排好；同时挂 3 个，完成一个就在下一局换上后面的。
struct Mission: Equatable {
    enum Kind: Int { case reach, combo, score, wilds, merges, survive }
    let id: Int
    let kind: Kind
    let target: Int
    var tier: Int { id / 6 }
    var bonus: Int { 100 * (tier + 1) }

    var text: String {
        switch kind {
        case .reach: return "合出「\(Palette.names[min(target, Palette.names.count - 1)])」"
        case .combo: return "打出 \(target) 连击"
        case .score: return "一局得 \(target) 分"
        case .wilds: return target == 1 ? "用掉 1 颗彩虹滴" : "一局用掉 \(target) 颗彩虹滴"
        case .merges: return "一局合成 \(target) 次"
        case .survive: return "坚持 \(target) 秒"
        }
    }

    /// 这一局的数据够不够完成它
    func done(_ s: RunStats) -> Bool {
        switch kind {
        case .reach: return s.maxLevel >= target
        case .combo: return s.bestCombo >= target
        case .score: return s.score >= target
        case .wilds: return s.wildUses >= target
        case .merges: return s.merges >= target
        case .survive: return Int(s.time) >= target
        }
    }

    static let ladder: [[Int]] = [
        [3, 4, 4, 5, 5, 6, 6, 7, 7, 8],                                   // reach
        [4, 6, 8, 11, 14, 17, 20, 24, 28, 35],                            // combo
        [500, 1000, 2000, 3000, 4000, 5500, 7000, 9000, 12000, 16000],    // score
        [1, 1, 2, 2, 3, 3, 4, 4, 5, 6],                                   // wilds
        [30, 50, 80, 100, 120, 140, 160, 180, 200, 230],                  // merges
        [45, 60, 70, 80, 90, 100, 110, 120, 130, 140],                    // survive
    ]

    static let all: [Mission] = (0..<60).map { i in
        let tier = i / 6, k = i % 6
        return Mission(id: i, kind: Kind(rawValue: k)!, target: ladder[k][tier])
    }
}

/// 一局里攒下的数据（任务判定用）
struct RunStats {
    var score = 0
    var maxLevel = 0
    var bestCombo = 0
    var wildUses = 0
    var merges = 0
    var time = 0.0
}

/// 任务进度：当前挂着的 3 个 + 下一个从哪儿取。纯逻辑，存取由外面负责。
struct MissionBoard: Equatable {
    var active: [Int]          // 3 个任务 id
    var next: Int              // 下一个要挂上的任务 id
    var completedThisRun: Set<Int> = []

    static let fresh = MissionBoard(active: [0, 1, 2], next: 3)

    var missions: [Mission] { active.compactMap { $0 < Mission.all.count ? Mission.all[$0] : nil } }
    var totalDone: Int { next - 3 }
    var allDone: Bool { active.isEmpty }

    /// 局中检查，返回这一帧新完成的任务
    mutating func check(_ s: RunStats) -> [Mission] {
        var newly: [Mission] = []
        for m in missions where !completedThisRun.contains(m.id) && m.done(s) {
            completedThisRun.insert(m.id); newly.append(m)
        }
        return newly
    }

    /// 一局结束：把完成的换成后面的新任务
    mutating func endRun() {
        active = active.compactMap { id in
            guard completedThisRun.contains(id) else { return id }
            defer { next += 1 }
            return next < Mission.all.count ? next : nil
        }
        completedThisRun = []
    }
}
