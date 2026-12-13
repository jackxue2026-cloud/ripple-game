import Foundation

/// 关卡目标
enum Goal: Equatable {
    case make(level: Int, count: Int)      // 合出 count 颗第 level 级（或更高级）的水滴
    case score(Int)                        // 得到这么多分
    case survive                           // 撑到时间结束（池塘不能满）
}

/// 一关的全部设定。坐标用 0…1 表示池塘里的相对位置。
struct LevelSpec {
    let id: Int
    let title: String
    let goal: Goal
    var drops: [Int] = []                  // 开局水滴的等级
    var wilds = 0                          // 开局彩虹滴数量
    var rocks: [(x: Double, y: Double, r: Double)] = []   // 石头（r 是 u 倍半径）
    var taps: Int? = nil                   // 水波次数上限
    var seconds: Double? = nil             // 时间上限
    var spawn = false                      // 会不会不断冒新水滴
    var spawnSpeed = 1.0                   // 出生间隔倍数（小于 1 更快）

    var goalText: String {
        switch goal {
        case .make(let l, let c): return "合出 \(c) 颗「\(Palette.names[l])」"
        case .score(let s): return "\(Int(seconds ?? 0)) 秒内得 \(s) 分"
        case .survive: return "撑过 \(Int(seconds ?? 0)) 秒"
        }
    }
}

enum Chapters {
    static let names = ["学会推", "石头", "彩虹"]

    private static let c = (0.5, 0.5, 26.0)

    static let all: [LevelSpec] = [
        // 第一章：学会推
        LevelSpec(id: 0, title: "第一滴", goal: .make(level: 1, count: 1), drops: [0, 0], taps: 4),
        LevelSpec(id: 1, title: "两对", goal: .make(level: 1, count: 2), drops: [0, 0, 0, 0], taps: 5),
        LevelSpec(id: 2, title: "叠起来", goal: .make(level: 2, count: 1), drops: [0, 0, 0, 0], taps: 7),
        LevelSpec(id: 3, title: "大带小", goal: .make(level: 2, count: 1), drops: [1, 0, 0], taps: 7),
        LevelSpec(id: 4, title: "一路合上去", goal: .make(level: 3, count: 1), drops: [1, 1, 1, 0, 0], taps: 14),
        LevelSpec(id: 5, title: "快手", goal: .score(120), seconds: 40, spawn: true),
        // 第二章：石头
        LevelSpec(id: 6, title: "绕过石头", goal: .make(level: 2, count: 1), drops: [0, 0, 0, 0],
                  rocks: [c], taps: 9),
        LevelSpec(id: 7, title: "石缝", goal: .make(level: 3, count: 1), drops: [2, 1, 1],
                  rocks: [(0.3, 0.5, 22), (0.7, 0.5, 22)], taps: 9),
        LevelSpec(id: 8, title: "三块石头", goal: .make(level: 1, count: 3), drops: [0, 0, 0, 0, 0, 0],
                  rocks: [(0.25, 0.3, 20), (0.75, 0.45, 20), (0.4, 0.75, 20)], taps: 7),
        LevelSpec(id: 9, title: "守住池塘", goal: .survive, rocks: [(0.3, 0.35, 22), (0.7, 0.65, 22)],
                  seconds: 45, spawn: true, spawnSpeed: 0.75),
        LevelSpec(id: 10, title: "莓", goal: .make(level: 4, count: 1), drops: [3, 2, 1, 0, 0],
                  rocks: [c], taps: 17),
        LevelSpec(id: 11, title: "石阵得分", goal: .score(300), rocks: [(0.25, 0.4, 22), (0.75, 0.6, 22)],
                  seconds: 60, spawn: true),
        // 第三章：彩虹
        LevelSpec(id: 12, title: "彩虹帮忙", goal: .make(level: 3, count: 1), drops: [2, 1, 0], wilds: 1, taps: 7),
        LevelSpec(id: 13, title: "一步登天", goal: .make(level: 5, count: 1), drops: [4, 3, 2, 1], wilds: 1, taps: 8),
        LevelSpec(id: 14, title: "双莓", goal: .make(level: 4, count: 2), drops: [3, 3, 3, 2, 2], taps: 8),
        LevelSpec(id: 15, title: "暴雨", goal: .survive, rocks: [(0.2, 0.3, 20), (0.8, 0.3, 20), (0.5, 0.7, 22)],
                  seconds: 60, spawn: true, spawnSpeed: 0.6),
        LevelSpec(id: 16, title: "大海", goal: .make(level: 6, count: 1), drops: [5, 4, 3, 2, 1, 1],
                  rocks: [(0.25, 0.5, 20), (0.75, 0.5, 20)], taps: 19),
        LevelSpec(id: 17, title: "终章", goal: .score(800), rocks: [(0.3, 0.4, 22), (0.7, 0.6, 22)],
                  seconds: 90, spawn: true),
    ]
}
