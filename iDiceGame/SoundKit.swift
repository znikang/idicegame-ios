import AVFoundation

/// Plays a short dice-rattle sound, synthesized in memory (no bundled audio file needed).
/// A handful of fast-decaying noise "clacks" at random offsets => a tumbling-dice rattle.
final class SoundKit {
    static let shared = SoundKit()
    private let wav: Data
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
