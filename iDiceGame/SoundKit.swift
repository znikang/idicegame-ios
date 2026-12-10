import AVFoundation

/// Plays a short dice-rattle sound, synthesized in memory (no bundled audio file needed).
/// A handful of fast-decaying noise "clacks" at random offsets => a tumbling-dice rattle.
final class SoundKit {
    static let shared = SoundKit()
    private let wav: Data
    private lazy var winWav: Data = SoundKit.makeFanfare()
    private var winPlayer: AVAudioPlayer?
    private var player: AVAudioPlayer?

    private init() {
        wav = SoundKit.makeRattle()
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func playRoll() {
        guard let p = try? AVAudioPlayer(data: wav) else { return }
        p.volume = 0.85
        p.prepareToPlay()
        p.play()
        player = p   // keep a strong ref until the next play
    }

    private lazy var snapWav: Data = SoundKit.makeSnap()
    private var snapPlayer: AVAudioPlayer?

    private lazy var tickWavs: [Data] = (0..<4).map { _ in SoundKit.makeTick() }
    private lazy var slamWav: Data = SoundKit.makeSlam()
    private var tickPlayers: [AVAudioPlayer] = []
    private var slamPlayer: AVAudioPlayer?

    /// One rattle of dice against the inside of the cup (call repeatedly while shaking).
    func playShakeTick(volume: Float = 1) {
        guard let p = try? AVAudioPlayer(data: tickWavs.randomElement()!) else { return }
        p.volume = volume
        p.play()
        tickPlayers.append(p)
        if tickPlayers.count > 6 { tickPlayers.removeFirst() }
    }

    /// The cup slammed down on the table.
    func playSlam() {
        guard let p = try? AVAudioPlayer(data: slamWav) else { return }
        p.play()
        slamPlayer = p
    }

    private static func pcm16(_ buf: [Double], sr: Int) -> Data {
        var d = Data(capacity: buf.count * 2)
        for v in buf {
            let s = Int16(max(-32767, min(32767, Int(v * 32767))))
            d.append(UInt8(truncatingIfNeeded: s)); d.append(UInt8(truncatingIfNeeded: s >> 8))
        }
        return wavHeader(samples: buf.count, sampleRate: sr) + d
    }

    private static func makeTick() -> Data {
        // 2–4 tiny clicks (dice hitting the cup wall) inside ~90 ms
        let sr = 22050
        let total = Int(Double(sr) * 0.09)
        var buf = [Double](repeating: 0, count: total)
        for _ in 0..<Int.random(in: 2...4) {
            let s0 = Int.random(in: 0..<(total - 600))
            let f = Double.random(in: 1800...3600)
            let amp = Double.random(in: 0.35...0.8)
            for i in 0..<600 {
                let t = Double(i) / Double(sr)
                buf[s0 + i] += amp * exp(-t * 260) * (sin(2 * .pi * f * t) * 0.6 + Double.random(in: -1...1) * 0.4)
            }
        }
        return pcm16(buf.map { $0 * 0.8 }, sr: sr)
    }

    private static func makeSlam() -> Data {
        // a low wooden thud plus the dice settling
        let sr = 22050
        let total = Int(Double(sr) * 0.45)
        let buf: [Double] = (0..<total).map { i in
            let t = Double(i) / Double(sr)
            let thud = sin(2 * .pi * (95 - 40 * t) * t) * exp(-t * 14) * 0.9
            let knock = Double.random(in: -1...1) * exp(-t * 90) * 0.5
            let settle = (0.06...0.2).contains(t) ? Double.random(in: -1...1) * 0.15 * exp(-(t - 0.06) * 30) : 0
            return (thud + knock + settle) * 0.9
        }
        return pcm16(buf, sr: sr)
    }

    /// A card slapped on the table.
    func playCard() {
        guard let p = try? AVAudioPlayer(data: snapWav) else { return }
        p.volume = 0.9
        p.prepareToPlay()
        p.play()
        snapPlayer = p
    }

    private static func makeSnap() -> Data {
        let sr = 22050.0
        let total = Int(sr * 0.09)
        var pcm = Data(capacity: total * 2)
        var last: Double = 0
        for i in 0..<total {
            let t = Double(i) / sr
            last = last * 0.35 + Double.random(in: -1...1) * 0.65
            let v = Int16(max(-32767, min(32767, Int(last * exp(-t * 70) * 0.8 * 32767))))
            pcm.append(UInt8(truncatingIfNeeded: v))
            pcm.append(UInt8(truncatingIfNeeded: v >> 8))
        }
        return wavHeader(samples: total, sampleRate: Int(sr)) + pcm
    }

    /// A short bright fanfare for the round winner / champion.
    func playWin() {
        guard let p = try? AVAudioPlayer(data: winWav) else { return }
        p.volume = 0.8
        p.prepareToPlay()
        p.play()
        winPlayer = p
    }

    private static func makeFanfare() -> Data {
        let sr = 22050.0
        // quick rising arpeggio, then a held major chord
        let notes: [(freqs: [Double], start: Double, len: Double)] = [
            ([392.00], 0.00, 0.16), ([523.25], 0.09, 0.16), ([659.25], 0.18, 0.16), ([783.99], 0.27, 0.18),
            ([1046.50, 783.99, 659.25], 0.38, 0.95),
        ]
        let total = Int(sr * 1.4)
        var buf = [Float](repeating: 0, count: total)
        for n in notes {
            let s0 = Int(n.start * sr), len = Int(n.len * sr)
            for f in n.freqs {
                for i in 0..<len where s0 + i < total {
                    let t = Double(i) / sr
                    let env = min(1, t / 0.006) * exp(-t * (n.len > 0.5 ? 2.6 : 9))
                    let w = sin(2 * .pi * f * t) + 0.35 * sin(4 * .pi * f * t) + 0.12 * sin(6 * .pi * f * t)
                    buf[s0 + i] += Float(w * env / Double(n.freqs.count))
                }
            }
        }
        let peak = max(0.0001, buf.map { abs($0) }.max() ?? 1)
        let scale = 0.85 / peak
        var pcm = Data(capacity: total * 2)
        for s in buf {
            let v = Int16(max(-32767, min(32767, Int(s * scale * 32767))))
            pcm.append(UInt8(truncatingIfNeeded: v))
            pcm.append(UInt8(truncatingIfNeeded: v >> 8))
        }
        return wavHeader(samples: total, sampleRate: Int(sr)) + pcm
    }

    private static func makeRattle() -> Data {
        let sr = 22050.0
        let total = Int(sr * 0.5)
        var buf = [Float](repeating: 0, count: total)
        var rng = SystemRandomNumberGenerator()
        // several clacks of filtered noise
        let clacks = 7
        for c in 0..<clacks {
            let start = Int(Double(c) / Double(clacks) * sr * 0.42 + Double.random(in: 0...0.02) * sr)
            let len = Int(sr * Double.random(in: 0.018...0.04))
            let amp = Float.random(in: 0.5...1.0, using: &rng)
            let decay = Float.random(in: 120...220)
            var last: Float = 0
            for n in 0..<len {
                let i = start + n
                if i >= total { break }
                let t = Float(n) / Float(sr)
                let white = Float.random(in: -1...1, using: &rng)
                // light low-pass to make it a "clack" not a hiss
                last = last * 0.55 + white * 0.45
                let env = expf(-decay * t)
                buf[i] += last * env * amp
            }
        }
        // normalize
        let peak = max(0.0001, buf.map { abs($0) }.max() ?? 1)
        let scale = 0.9 / peak

        var pcm = Data(capacity: total * 2)
        for s in buf {
            let v = Int16(max(-32767, min(32767, Int(s * scale * 32767))))
            pcm.append(UInt8(truncatingIfNeeded: v))
            pcm.append(UInt8(truncatingIfNeeded: v >> 8))
        }
        return wavHeader(samples: total, sampleRate: Int(sr)) + pcm
    }

    private static func wavHeader(samples: Int, sampleRate: Int) -> Data {
        let dataSize = samples * 2
        var d = Data()
        func str(_ s: String) { d.append(s.data(using: .ascii)!) }
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        str("RIFF"); u32(36 + dataSize); str("WAVE")
        str("fmt "); u32(16); u16(1); u16(1); u32(sampleRate); u32(sampleRate * 2); u16(2); u16(16)
        str("data"); u32(dataSize)
        return d
    }
}
