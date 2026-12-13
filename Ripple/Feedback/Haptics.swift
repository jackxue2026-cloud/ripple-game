import UIKit

/// 震动：点水轻、合成越高级越重。
final class Haptics {
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let note = UINotificationFeedbackGenerator()
    private var lastBump = Date.distantPast
    var enabled = true

    func prepare() { soft.prepare(); rigid.prepare(); heavy.prepare() }

    func ripple(_ s: Double) { guard enabled else { return }; soft.impactOccurred(intensity: 0.45 + 0.55 * s) }
    func merge(level: Int, combo: Int) {
        guard enabled else { return }
        let k = min(1, 0.45 + Double(level) * 0.07 + Double(min(combo, 4)) * 0.05)
        if level >= 5 { heavy.impactOccurred(intensity: k) } else { rigid.impactOccurred(intensity: k) }
    }
    func bump(_ v: Double) {
        guard enabled, Date().timeIntervalSince(lastBump) > 0.08 else { return }
        lastBump = Date(); soft.impactOccurred(intensity: min(0.5, v / 600))
    }
    /// 漩涡转起来：一重一轻
    func vortexStart() {
        guard enabled else { return }
        heavy.impactOccurred(intensity: 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.soft.impactOccurred(intensity: 0.6) }
    }
    func moon() { guard enabled else { return }; note.notificationOccurred(.success) }
    func over() { guard enabled else { return }; note.notificationOccurred(.error) }
    func denied() { guard enabled else { return }; note.notificationOccurred(.warning) }
}
