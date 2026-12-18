import Foundation

/// A recorded instrument: a few notes in a soft and a harder layer, repitched in between.
public struct SampledInstrument: Sendable {
    let prefix: String
    public let roots: [Int]
    public var layers: Int { hardAbove > 1 ? 1 : 2 }
    /// How far each root is from equal temperament, in cents, measured from the shipped files.
    /// Playback corrects it to match the other voices.
    let cents: [Double]
    /// Notes at or above this velocity use the harder layer.
    let hardAbove: Double

    public func name(midi: Int, layer: Int) -> String { "\(prefix)_\(midi)_\(layer)" }

    /// Salamander Grand Piano: every minor third from C1 to C7 (a real piano is stretch-tuned).
    public static let piano = SampledInstrument(
        prefix: "piano", roots: Array(stride(from: 24, through: 96, by: 3)),
        cents: [-24.3, -17.0, -10.5, -7.6, -11.4, -11.2, -5.3, -6.2, -3.6, -1.7, -5.5, 0.9, 0.6,
                1.7, -3.4, 0.3, 4.8, 2.6, 3.7, 7.8, 7.3, 8.2, 13.9, 13.3, 23.6],
        hardAbove: 0.05)

    /// jRhodes3d, a 1977 Rhodes Mark I: every fourth white key.
    public static let electricPiano = SampledInstrument(
        prefix: "ep", roots: [29, 35, 40, 45, 50, 55, 59, 62, 65, 71, 76, 81, 86, 91, 96],
        cents: [-0.8, 1.1, 6.8, 3.2, 6.4, 3.3, 2.3, 5.0, -0.3, 3.5, 4.5, 4.3, 3.8, 5.1, 3.8],
        hardAbove: 0.055)
}

extension SampledInstrument {
    private static func solo(_ name: String, _ roots: [Int], _ cents: [Double]? = nil) -> Self {
        Self(prefix: name, roots: roots, cents: cents ?? Array(repeating: 0, count: roots.count), hardAbove: 2)
    }

    static let library: [(Instrument, Self)] = [
        (.ep, .electricPiano), (.piano, .piano),
        (.bass, solo("bass", [31,36,40,45,49], [-23,-19,-13,6,4])),
        (.cello, solo("cello", [43,50,53,57,60,64,67])),
        (.viola, solo("viola", [55,62,65,69,72,76,79,83])),
        (.flute, solo("flute", [60,64,69,72,76,81,84,88,93])),
        (.reed, solo("reed", [53,58,62,65,70,74,77,82,86])),
        (.harp, solo("harp", [45,48,55,59,65,69,72,76,79], [-6,-3,-8,-15,-1,-11,-12,-12,-4])),
        (.wood, solo("wood", [55,59,65,72,79,83,89])),
        (.organ, solo("organ", [42,48,54,60,66,72,78,84])),
        (.upright, solo("upright", [45,53,61,69,77,85], [-14,-3,1,3,4,14])),
        (.shaker, solo("shaker", [60])), (.bongo, solo("bongo", [60]))
    ]
}

/// Holds one instrument's decoded notes for the audio thread. Filled once from another thread
/// and kept until the synth goes away, so a ringing note never loses its buffer.
final class SampleBank {
    struct Slot {
        var l: UnsafeMutablePointer<Int16>?, r: UnsafeMutablePointer<Int16>?
        var count = 0, rate = 32000.0
    }

    let instrument: SampledInstrument
    private let size: Int
    let slots: UnsafeMutablePointer<Slot>
    /// Set only when every note is in place.
    private(set) var ready = false
    private var filled = 0

    init(_ instrument: SampledInstrument) {
        self.instrument = instrument
        size = instrument.roots.count * instrument.layers
        slots = .allocate(capacity: size)
        slots.initialize(repeating: Slot(), count: size)
    }

    deinit {
        for i in 0..<size { slots[i].l?.deallocate(); slots[i].r?.deallocate() }
        slots.deallocate()
    }

    /// Slot and playback ratio for a note, from the nearest recorded root. Does not allocate.
    func note(frequency: Double, velocity: Double, sampleRate: Double) -> (slot: Int, step: Double) {
        let midi = 69 + 12 * log2(frequency / 440)
        var root = 0
        for i in 1..<instrument.roots.count
        where abs(Double(instrument.roots[i]) - midi) < abs(Double(instrument.roots[root]) - midi) { root = i }
        let index = root * instrument.layers + (instrument.layers > 1 && velocity >= instrument.hardAbove ? 1 : 0)
        let semitones = midi - Double(instrument.roots[root]) - instrument.cents[root] / 100
        return (index, pow(2, semitones / 12) * slots[index].rate / sampleRate)
    }

    func set(midi: Int, layer: Int, _ sample: SceneSample) {
        guard let root = instrument.roots.firstIndex(of: midi), (0..<instrument.layers).contains(layer),
              sample.left.count > 1, sample.left.count == sample.right.count else { return }
        let i = root * instrument.layers + layer
        guard slots[i].count == 0 else { return }
        let n = sample.left.count
        let l = UnsafeMutablePointer<Int16>.allocate(capacity: n)
        let r = UnsafeMutablePointer<Int16>.allocate(capacity: n)
        sample.left.withUnsafeBufferPointer { l.update(from: $0.baseAddress!, count: n) }
        sample.right.withUnsafeBufferPointer { r.update(from: $0.baseAddress!, count: n) }
        slots[i] = Slot(l: l, r: r, count: n, rate: sample.rate)
        filled += 1
        if filled == size { ready = true }
    }
}
