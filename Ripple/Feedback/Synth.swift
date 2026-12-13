import AVFoundation
import os

/// 实时合成的小音效：不用录音文件，全部是正弦/三角波 + 包络。
final class Synth {
    struct Voice {
        var freq: Double
        var endFreq: Double
        var dur: Double
        var vol: Double
        var triangle: Bool
        var delay: Double
        var t: Double = 0
        var phase: Double = 0
    }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let inbox = OSAllocatedUnfairLock(initialState: [Voice]())
    private var voices: [Voice] = []          // 只在音频线程里用
    private var sampleRate = 44100.0
    var muted = false

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if sampleRate <= 0 { sampleRate = 44100 }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        voices.reserveCapacity(64)
        let node = AVAudioSourceNode(format: format) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frameCount: Int(frameCount), abl: abl)
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.8
        try? engine.start()
    }

    func resume() { if !engine.isRunning { try? engine.start() } }

    private func render(frameCount: Int, abl: UnsafeMutablePointer<AudioBufferList>) -> Void {
        let fresh = inbox.withLock { (box: inout [Voice]) -> [Voice] in let v = box; box.removeAll(keepingCapacity: true); return v }
        if !fresh.isEmpty { voices.append(contentsOf: fresh) }
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        let dt = 1 / sampleRate
        let floor = log(0.0001)
        for frame in 0..<frameCount {
            var sum = 0.0
            for k in voices.indices {
                if voices[k].delay > 0 { voices[k].delay -= dt; continue }
                let v = voices[k]
                if v.t >= v.dur { continue }
                let p = v.t / v.dur
                let f = v.freq * pow(v.endFreq / v.freq, p)
                let env = v.t < 0.008 ? v.t / 0.008 : exp(floor * p)
                let ph = voices[k].phase
                let wave = v.triangle ? (2 / Double.pi) * asin(sin(ph)) : sin(ph)
                sum += wave * env * v.vol
                voices[k].phase = ph + 2 * .pi * f * dt
                voices[k].t += dt
            }
            let out = Float(tanh(sum * 1.2) * 0.85)
            for b in buffers { b.mData?.assumingMemoryBound(to: Float.self)[frame] = out }
        }
        voices.removeAll { $0.delay <= 0 && $0.t >= $0.dur }
    }

    private func tone(_ f: Double, _ dur: Double, vol: Double, to: Double? = nil, triangle: Bool = false, delay: Double = 0) {
        if muted { return }
        let v = Voice(freq: f, endFreq: to ?? f, dur: dur, vol: vol, triangle: triangle, delay: delay)
        inbox.withLock { $0.append(v) }
    }

    // 五声音阶：合成越高级、连击越多，音越高
    private static let penta: [Double] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26]
    private func note(_ i: Int) -> Double { 523.25 * pow(2, Self.penta[min(max(i, 0), Self.penta.count - 1)] / 12) }

    func ripple(_ s: Double) { tone(900 - s * 300, 0.18, vol: 0.22, to: 260 - s * 80); tone(1800, 0.05, vol: 0.04, triangle: true) }
    func merge(level: Int, combo: Int) {
        let f = note(level + min(combo, 4))
        tone(f, 0.5, vol: 0.25); tone(f * 2, 0.35, vol: 0.06, triangle: true); tone(f * 1.5, 0.4, vol: 0.07, delay: 0.06)
    }
    func bump(_ v: Double) { tone(.random(in: 180...240), 0.06, vol: min(0.06, v * 0.0004)) }
    func moon() { for (i, k) in [0.0, 4, 7, 12, 16].enumerated() { tone(523 * pow(2, k / 12), 1.2, vol: 0.16, delay: Double(i) * 0.07) } }
    func over() { for (i, k) in [12.0, 7, 4, 0].enumerated() { tone(392 * pow(2, k / 12), 0.6, vol: 0.15, delay: Double(i) * 0.13) } }
    func spawn() { tone(.random(in: 1400...1700), 0.08, vol: 0.035) }
    /// 彩虹滴出现：一串上行的小铃声
    func wildSpawn() { for i in 0..<4 { tone(note(5 + i * 2), 0.25, vol: 0.06, triangle: true, delay: Double(i) * 0.05) } }
    /// 彩虹滴用掉：闪亮的和弦
    func wildUse() { for (i, k) in [0.0, 7, 12, 19].enumerated() { tone(784 * pow(2, k / 12), 0.6, vol: 0.1, delay: Double(i) * 0.03) } }
    /// 漩涡出现：两声低低的「咕噜」
    func vortexSpawn() { tone(320, 0.25, vol: 0.12, to: 180); tone(260, 0.25, vol: 0.1, to: 150, delay: 0.18) }
    /// 漩涡转起来：一段往上卷的呼啸，持续约 2.5 秒
    func vortexStart() {
        tone(110, Tuning.vortexDuration, vol: 0.18, to: 330)
        tone(165, Tuning.vortexDuration, vol: 0.08, to: 495, triangle: true)
        for i in 0..<6 { tone(note(2 + i), 0.3, vol: 0.05, triangle: true, delay: 0.3 + Double(i) * 0.35) }
    }
    func denied() { tone(140, 0.1, vol: 0.08) }
}
