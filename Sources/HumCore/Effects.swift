import Foundation

/// Stereo reverb: pre-delay and diffusion into an eight-line feedback delay network mixed
/// by a Hadamard matrix, with high frequencies dying away faster than the rest.
/// Does not allocate while processing.
final class Reverb {
    private static let lineCount = 8
    /// Delay lengths in milliseconds, spread so their echoes don't line up.
    private static let lengths = [29.7, 37.1, 41.1, 43.7, 53.0, 59.9, 67.7, 73.1]

    private struct Line { var buf: UnsafeMutablePointer<Float>; var size: Int; var pos = 0 }
    private let lines: UnsafeMutablePointer<Line>
    private let diffusers: UnsafeMutablePointer<Line>   // two allpasses per channel
    private let pre: UnsafeMutablePointer<Line>         // one pre-delay per channel
    private let gains: UnsafeMutablePointer<Double>
    private let damped: UnsafeMutablePointer<Double>
    private let taps: UnsafeMutablePointer<Double>
    private let damping: Double
    /// Matches the level of the reverb this replaced.
    private let level: Double

    init(sampleRate: Double, decaySeconds: Double = 1.7, level: Double = 0.0781) {
        self.level = level
        damping = 1 - exp(-2 * .pi * 5000 / sampleRate)
        func line(_ ms: Double) -> Line {
            let n = max(1, Int(ms / 1000 * sampleRate))
            let b = UnsafeMutablePointer<Float>.allocate(capacity: n)
            b.initialize(repeating: 0, count: n)
            return Line(buf: b, size: n)
        }
        lines = .allocate(capacity: Self.lineCount)
        gains = .allocate(capacity: Self.lineCount)
        damped = .allocate(capacity: Self.lineCount)
        taps = .allocate(capacity: Self.lineCount)
        for (i, ms) in Self.lengths.enumerated() {
            (lines + i).initialize(to: line(ms))
            // Each pass loses the share of 60 dB that its length takes out of the decay time.
            gains[i] = pow(10, -3 * ms / 1000 / decaySeconds)
        }
        damped.initialize(repeating: 0, count: Self.lineCount)
        taps.initialize(repeating: 0, count: Self.lineCount)
        diffusers = .allocate(capacity: 4)
        for (i, ms) in [4.9, 12.7, 5.7, 11.3].enumerated() { (diffusers + i).initialize(to: line(ms)) }
        pre = .allocate(capacity: 2)
        for (i, ms) in [18.0, 23.0].enumerated() { (pre + i).initialize(to: line(ms)) }
    }

    deinit {
        for i in 0..<Self.lineCount { lines[i].buf.deallocate() }
        for i in 0..<4 { diffusers[i].buf.deallocate() }
        for i in 0..<2 { pre[i].buf.deallocate() }
        lines.deallocate(); diffusers.deallocate(); pre.deallocate()
        gains.deallocate(); damped.deallocate(); taps.deallocate()
    }

    @inline(__always) private func delay(_ d: UnsafeMutablePointer<Line>, _ x: Double) -> Double {
        let y = Double(d.pointee.buf[d.pointee.pos])
        d.pointee.buf[d.pointee.pos] = Float(x)
        d.pointee.pos += 1; if d.pointee.pos == d.pointee.size { d.pointee.pos = 0 }
        return y
    }

    @inline(__always) private func allpass(_ d: UnsafeMutablePointer<Line>, _ x: Double) -> Double {
        let delayed = Double(d.pointee.buf[d.pointee.pos])
        let v = x + 0.6 * delayed
        d.pointee.buf[d.pointee.pos] = Float(v)
        d.pointee.pos += 1; if d.pointee.pos == d.pointee.size { d.pointee.pos = 0 }
        return delayed - 0.6 * v
    }

    func process(_ inL: Double, _ inR: Double) -> (Double, Double) {
        let l = allpass(diffusers + 1, allpass(diffusers, delay(pre, inL)))
        let r = allpass(diffusers + 3, allpass(diffusers + 2, delay(pre + 1, inR)))

        var outL = 0.0, outR = 0.0
        for i in 0..<Self.lineCount {
            let y = Double(lines[i].buf[lines[i].pos])
            damped[i] += (y - damped[i]) * damping
            taps[i] = damped[i] * gains[i]
            // Two sign patterns that are orthogonal, so left and right are decorrelated.
            outL += i & 2 == 0 ? y : -y
            outR += i & 4 == 0 ? y : -y
        }
        // Fast Hadamard transform: every line feeds every other one.
        var h = 1
        while h < Self.lineCount {
            var i = 0
            while i < Self.lineCount {
                for j in i..<(i + h) {
                    let a = taps[j], b = taps[j + h]
                    taps[j] = a + b; taps[j + h] = a - b
                }
                i += h * 2
            }
            h *= 2
        }
        let norm = 1 / Double(Self.lineCount).squareRoot()
        for i in 0..<Self.lineCount {
            _ = delay(lines + i, taps[i] * norm + (i & 1 == 0 ? l : r))
        }
        return (outL * level, outR * level)
    }
}

/// Stereo look-ahead peak limiter. The signal is delayed a few milliseconds so the gain is
/// already down when a peak arrives; below the ceiling it passes through untouched.
final class Limiter {
    private let ceiling = 0.89          // about −1 dBFS
    private let size: Int
    private let left, right: UnsafeMutablePointer<Double>
    private var pos = 0
    private var gain = 1.0
    private var target = 1.0
    private var hold = 0
    private let attack, release: Double

    init(sampleRate: Double) {
        size = Int(sampleRate * 0.004)
        left = .allocate(capacity: size); left.initialize(repeating: 0, count: size)
        right = .allocate(capacity: size); right.initialize(repeating: 0, count: size)
        attack = 1 - exp(-5 / Double(size))                 // settled within the look-ahead
        release = 1 - exp(-1 / (0.15 * sampleRate))
    }

    deinit { left.deallocate(); right.deallocate() }

    @inline(__always) func process(_ l: Double, _ r: Double) -> (Double, Double) {
        let peak = max(abs(l), abs(r))
        let needed = peak > ceiling ? ceiling / peak : 1
        if needed <= target {
            target = needed; hold = size
        } else if hold > 0 {
            hold -= 1                   // keep it down until that peak has left the delay
        } else {
            target += (needed - target) * release
        }
        gain += (target - gain) * (target < gain ? attack : 1)
        let outL = left[pos], outR = right[pos]
        left[pos] = l; right[pos] = r
        pos += 1; if pos == size { pos = 0 }
        // The clamp only catches what the smoothed attack leaves over.
        return (min(ceiling, max(-ceiling, outL * gain)), min(ceiling, max(-ceiling, outR * gain)))
    }
}
