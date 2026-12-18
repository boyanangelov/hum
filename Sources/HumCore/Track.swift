import Foundation

/// A musical style. The selected `Mode` still decides key, base tempo and modulation
/// rate; the track decides instrumentation, rhythm and feel.
public enum Track: Int, CaseIterable, Identifiable, Sendable {
    // New cases are appended: raw values are persisted and used by hum-render.
    case ambient, lofi, piano, pulse, drone, dream, chill, downtempo, acoustic

    case berlin, jazz, classical, tape, tokyo, space, organic, dub, library, glitch, nordic, bossa

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .ambient: "Ambient"
        case .lofi: "Lo-fi"
        case .piano: "Piano"
        case .pulse: "Pulse"
        case .drone: "Drone"
        case .dream: "Dream"
        case .chill: "Chill"
        case .downtempo: "Downtempo"
        case .acoustic: "Acoustic"
        case .berlin: "Berlin"
        case .jazz: "Jazz Room"
        case .classical: "Neoclassical"
        case .tape: "Tape"
        case .tokyo: "Tokyo"
        case .space: "Space"
        case .organic: "Organic"
        case .dub: "Dub"
        case .library: "Library"
        case .glitch: "Glitch"
        case .nordic: "Nordic"
        case .bossa: "Bossa"
        }
    }

    public var subtitle: String {
        switch self {
        case .ambient: "Warm pads, glassy bells"
        case .lofi: "Rhodes, swung beats, vinyl"
        case .piano: "Sparse grand-piano patterns"
        case .pulse: "Arpeggios, steady kick"
        case .drone: "Slow, deep, beatless"
        case .dream: "Tape-warped keys, slow bells"
        case .chill: "Grand piano, soft beats, vinyl"
        case .downtempo: "Syncopated drums, soft electric piano"
        case .acoustic: "Fingerpicked nylon strings, soft backing"
        case .berlin: "Analog sequences, four on the floor"
        case .jazz: "Upright trio, brushed swing"
        case .classical: "Piano and cello in triple time"
        case .tape: "Dusty keys, half-time beat"
        case .tokyo: "Pentatonic harp and flute"
        case .space: "Granular clouds, drifting organ"
        case .organic: "Marimba, hand drums in 6/8"
        case .dub: "Offbeat organ, deep bass, echo"
        case .library: "Chamber strings and clarinet"
        case .glitch: "Broken beats, tiny electronic cuts"
        case .nordic: "Open piano, long bowed strings"
        case .bossa: "Nylon guitar, syncopated shaker"
        }
    }

    public var symbol: String {
        switch self {
        case .ambient: "cloud"
        case .lofi: "headphones"
        case .piano: "pianokeys"
        case .pulse: "metronome"
        case .drone: "infinity"
        case .dream: "wand.and.stars"
        case .chill: "sun.haze"
        case .downtempo: "waveform.path"
        case .acoustic: "guitars"
        case .berlin: "waveform.path"
        case .jazz: "music.quarternote.3"
        case .classical: "pianokeys"
        case .tape: "recordingtape"
        case .tokyo: "moon.haze"
        case .space: "sparkles"
        case .organic: "leaf"
        case .dub: "speaker.wave.3"
        case .library: "books.vertical"
        case .glitch: "waveform.badge.plus"
        case .nordic: "snowflake"
        case .bossa: "sun.horizon"
        }
    }

    var params: TrackParams { TrackParams.table[rawValue] }

    fileprivate var makeParams: TrackParams {
        switch self {
        case .ambient:
            TrackParams(padLevel: 1, chordInst: nil, melodyInst: .bell, melodyDensity: 1,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 1,
                        swing: 0, tempoScale: 1, minBpm: 40, maxBpm: 100, crackle: 0,
                        chordBars: 2, brightness: 1, wobble: 0, reverbScale: 1, gain: 0.94)
        case .lofi:
            TrackParams(padLevel: 0.3, chordInst: .ep, melodyInst: .ep, melodyDensity: 0.55,
                        drums: .lofi, arp: false, bassPlucked: true, bassLevel: 1.3,
                        swing: 0.16, tempoScale: 1, minBpm: 62, maxBpm: 86, crackle: 1,
                        chordBars: 1, brightness: 0.8, wobble: 0.0035, reverbScale: 0.6, gain: 1.03)
        case .piano:
            TrackParams(padLevel: 0.22, chordInst: .piano, melodyInst: .piano, melodyDensity: 0.7,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.45,
                        swing: 0, tempoScale: 0.9, minBpm: 42, maxBpm: 84, crackle: 0,
                        chordBars: 2, brightness: 0.9, wobble: 0, reverbScale: 1.05, gain: 2.52)
        case .pulse:
            TrackParams(padLevel: 0.6, chordInst: nil, melodyInst: .bell, melodyDensity: 0.35,
                        drums: .house, arp: true, bassPlucked: true, bassLevel: 1.1,
                        swing: 0, tempoScale: 1.45, minBpm: 96, maxBpm: 122, crackle: 0,
                        chordBars: 2, brightness: 1.15, wobble: 0, reverbScale: 0.8, gain: 0.68)
        case .drone:
            TrackParams(padLevel: 1.2, chordInst: nil, melodyInst: .bell, melodyDensity: 0.25,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 1.3,
                        swing: 0, tempoScale: 0.7, minBpm: 30, maxBpm: 70, crackle: 0,
                        chordBars: 4, brightness: 0.7, wobble: 0, reverbScale: 1.4, gain: 0.83)
        case .dream:
            TrackParams(padLevel: 0.7, chordInst: .ep, melodyInst: .bell, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.9,
                        swing: 0, tempoScale: 0.8, minBpm: 36, maxBpm: 80, crackle: 0.3,
                        chordBars: 2, brightness: 0.85, wobble: 0.005, reverbScale: 1.4, gain: 1.30)
        case .chill:
            TrackParams(padLevel: 0.2, chordInst: .piano, melodyInst: .piano, melodyDensity: 0.6,
                        drums: .lofi, arp: false, bassPlucked: true, bassLevel: 1.2,
                        swing: 0.14, tempoScale: 1, minBpm: 62, maxBpm: 88, crackle: 0.7,
                        chordBars: 1, brightness: 0.8, wobble: 0.002, reverbScale: 0.8, gain: 1.30)
        case .downtempo:
            TrackParams(padLevel: 0.35, chordInst: .ep, melodyInst: nil, melodyDensity: 0,
                        drums: .downtempo, arp: false, bassPlucked: true, bassLevel: 1,
                        swing: 0.06, tempoScale: 1.05, minBpm: 48, maxBpm: 88, crackle: 0,
                        chordBars: 2, brightness: 0.8, wobble: 0, reverbScale: 0.7, gain: 1.40)
        case .acoustic:
            TrackParams(padLevel: 0.22, chordInst: .nylon, melodyInst: nil, melodyDensity: 0,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.24,
                        swing: 0, tempoScale: 0.9, minBpm: 40, maxBpm: 80, crackle: 0,
                        chordBars: 2, brightness: 0.9, wobble: 0, reverbScale: 0.75, gain: 2.55)
        case .berlin:
            TrackParams(padLevel: 0.52, chordInst: nil, melodyInst: .arp, melodyDensity: 0.6,
                        drums: .house, arp: false, bassPlucked: true, bassLevel: 1.25,
                        swing: 0, tempoScale: 1.42, minBpm: 94, maxBpm: 124, crackle: 0,
                        chordBars: 2, brightness: 0.88, wobble: 0, reverbScale: 0.72, gain: 0.74)
        case .jazz:
            TrackParams(padLevel: 0.24, chordInst: nil, melodyInst: .reed, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.32,
                        swing: 0.22, tempoScale: 1.1, minBpm: 62, maxBpm: 104, crackle: 0,
                        chordBars: 1, brightness: 1, wobble: 0, reverbScale: 0.75, gain: 1.38)
        case .classical:
            TrackParams(padLevel: 0.29, chordInst: nil, melodyInst: .viola, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.38,
                        swing: 0, tempoScale: 1.08, minBpm: 54, maxBpm: 94, crackle: 0,
                        chordBars: 1, brightness: 0.91, wobble: 0, reverbScale: 1.15, gain: 1.85)
        case .tape:
            TrackParams(padLevel: 0.55, chordInst: nil, melodyInst: .ep, melodyDensity: 0.6,
                        drums: .downtempo, arp: false, bassPlucked: true, bassLevel: 1,
                        swing: 0.12, tempoScale: 0.87, minBpm: 54, maxBpm: 82, crackle: 0.8,
                        chordBars: 2, brightness: 0.58, wobble: 0.006, reverbScale: 0.9, gain: 1.34)
        case .tokyo:
            TrackParams(padLevel: 0.54, chordInst: nil, melodyInst: .flute, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.55,
                        swing: 0, tempoScale: 0.96, minBpm: 50, maxBpm: 90, crackle: 0,
                        chordBars: 2, brightness: 0.9, wobble: 0, reverbScale: 1.14, gain: 1.35)
        case .space:
            TrackParams(padLevel: 1, chordInst: nil, melodyInst: .bell, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.96,
                        swing: 0, tempoScale: 0.64, minBpm: 32, maxBpm: 62, crackle: 0,
                        chordBars: 4, brightness: 0.72, wobble: 0, reverbScale: 1.6, gain: 1.04)
        case .organic:
            TrackParams(padLevel: 0.36, chordInst: nil, melodyInst: .wood, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.7,
                        swing: 0, tempoScale: 1.14, minBpm: 58, maxBpm: 98, crackle: 0,
                        chordBars: 1, brightness: 1, wobble: 0, reverbScale: 0.85, gain: 1.03)
        case .dub:
            TrackParams(padLevel: 0.38, chordInst: nil, melodyInst: .ep, melodyDensity: 0.6,
                        drums: .downtempo, arp: false, bassPlucked: true, bassLevel: 1.65,
                        swing: 0.06, tempoScale: 0.94, minBpm: 58, maxBpm: 84, crackle: 0,
                        chordBars: 2, brightness: 0.76, wobble: 0, reverbScale: 1, gain: 1.42)
        case .library:
            TrackParams(padLevel: 0.24, chordInst: nil, melodyInst: .reed, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.35,
                        swing: 0, tempoScale: 0.9, minBpm: 48, maxBpm: 80, crackle: 0,
                        chordBars: 2, brightness: 0.86, wobble: 0, reverbScale: 1, gain: 1.75)
        case .glitch:
            TrackParams(padLevel: 0.5, chordInst: nil, melodyInst: .arp, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.88,
                        swing: 0.085, tempoScale: 1.22, minBpm: 72, maxBpm: 112, crackle: 0,
                        chordBars: 1, brightness: 1.15, wobble: 0, reverbScale: 0.85, gain: 1.34)
        case .nordic:
            TrackParams(padLevel: 0.66, chordInst: nil, melodyInst: .viola, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.69,
                        swing: 0, tempoScale: 0.74, minBpm: 38, maxBpm: 70, crackle: 0,
                        chordBars: 2, brightness: 0.68, wobble: 0, reverbScale: 1.35, gain: 1.35)
        case .bossa:
            TrackParams(padLevel: 0.21, chordInst: nil, melodyInst: .flute, melodyDensity: 0.6,
                        drums: .none, arp: false, bassPlucked: false, bassLevel: 0.38,
                        swing: 0, tempoScale: 1.27, minBpm: 72, maxBpm: 110, crackle: 0,
                        chordBars: 1, brightness: 1.06, wobble: 0, reverbScale: 0.72, gain: 1.72)
        }
    }
}

enum Instrument: Int, CaseIterable {
    case bell, ep, piano, arp, nylon, cello, viola, bass, flute, reed, harp, wood, organ, upright, shaker, bongo
    case kalimba, analog, vibraphone, brush, steel, felt, wurli
}
enum DrumKit: Int { case none, lofi, house, downtempo }

extension Track {
    var sleepGain: Double {
        switch self {
        case .ambient, .dream: 0.85
        case .drone: 0.97
        case .lofi, .pulse, .chill, .downtempo: 1.12
        default: 1
        }
    }

    var echoMix: Double {
        switch self {
        case .ambient, .dream, .drone: 0.32
        case .dub: 0.68
        case .space, .tokyo: 0.44
        case .pulse: 0.18
        default: 0.12
        }
    }
}

struct TrackParams {
    let padLevel: Double
    let chordInst: Instrument?
    let melodyInst: Instrument?
    let melodyDensity: Double
    let drums: DrumKit
    let arp: Bool
    let bassPlucked: Bool
    let bassLevel: Double
    let swing: Double          // fraction of a 16th the even steps are lengthened by
    let tempoScale: Double
    let minBpm: Double
    let maxBpm: Double
    let crackle: Double
    let chordBars: Int
    let brightness: Double
    let wobble: Double         // tape wow depth (pitch ratio)
    let reverbScale: Double
    var gain: Double = 1     // loudness normalisation

    static let table: [TrackParams] = Track.allCases.map(\.makeParams)
}

/// 16-step drum patterns (velocity per step). Index by [DrumKit raw value][variant].
/// Variant 0 is the original groove; the others rotate in every few bars.
enum DrumPatterns {
    private static let none = Array(repeating: 0.0, count: 16)
    static let variantCount = 3

    static let kick: [[[Double]]] = [
        [none, none, none],
        [   // lofi
            [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.8, 0, 0, 0, 0, 0],
            [1, 0, 0, 0, 0, 0, 0.5, 0, 0, 0, 1, 0, 0, 0, 0, 0],
            [1, 0, 0, 0, 0, 0, 0, 0, 0, 0.6, 0, 0.8, 0, 0, 0, 0],
        ],
        [   // house
            [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
            [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0.35],
            [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0.4, 1, 0, 0, 0],
        ],
    ]
    static let snare: [[[Double]]] = [
        [none, none, none],
        [   // lofi
            [0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 0, 0, 0.9, 0, 0, 0],
            [0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 0, 0, 0.9, 0, 0, 0.3],
            [0, 0, 0, 0, 0.8, 0, 0, 0, 0, 0, 0.25, 0, 0.9, 0, 0, 0],
        ],
        [   // house
            [0, 0, 0, 0, 0.55, 0, 0, 0, 0, 0, 0, 0, 0.55, 0, 0, 0],
            [0, 0, 0, 0, 0.55, 0, 0, 0, 0, 0, 0, 0, 0.55, 0, 0, 0.25],
            [0, 0, 0, 0, 0.4, 0, 0, 0, 0, 0, 0, 0, 0.55, 0, 0.2, 0],
        ],
    ]
    static let hat: [[[Double]]] = [
        [none, none, none],
        [   // lofi
            [0.7, 0, 0.35, 0, 0.7, 0, 0.35, 0, 0.7, 0, 0.35, 0, 0.7, 0, 0.35, 0],
            [0.6, 0, 0.6, 0, 0.6, 0, 0.6, 0, 0.6, 0, 0.6, 0, 0.6, 0, 0.6, 0],
            [0.7, 0, 0, 0, 0.5, 0, 0.3, 0, 0.7, 0, 0, 0, 0.5, 0, 0.3, 0],
        ],
        [   // house
            [0.2, 0.25, 0.7, 0.25, 0.2, 0.25, 0.7, 0.25, 0.2, 0.25, 0.7, 0.25, 0.2, 0.25, 0.7, 0.3],
            [0, 0, 0.7, 0, 0, 0, 0.7, 0, 0, 0, 0.7, 0, 0, 0, 0.7, 0.3],
            [0.3, 0.2, 0.7, 0.2, 0.3, 0.2, 0.7, 0.5, 0.3, 0.2, 0.7, 0.2, 0.3, 0.2, 0.7, 0.2],
        ],
    ]
    /// Steps where the house hat is open (longer decay).
    static let houseOpen: [Bool] = (0..<16).map { $0 % 4 == 2 }
}

/// Arpeggio step orders: indexes into the chord (0-3) with 4-7 an octave up.
enum ArpPatterns {
    static let orders: [[Int]] = [
        [0, 1, 2, 3, 4, 5, 6, 7, 6, 5, 4, 3, 2, 1],   // up and down (original)
        [0, 1, 2, 3, 4, 5, 6, 7],                      // up
        [0, 2, 1, 3, 4, 6, 5, 7],                      // zig-zag
        [0, 3, 1, 3, 2, 3, 1, 3],                      // bouncing on the top voice
    ]
    /// Probability that an off-beat 16th plays (downbeats always do).
    static let density: [Double] = [1, 1, 0.8, 0.6]
}

/// Piano broken-chord figures (chord-tone index per 8th note).
enum PianoPatterns {
    static let figures: [[Int]] = [
        [0, 2, 1, 3, 2, 1, 3, 2],
        [0, 1, 2, 3, 2, 1, 2, 3],
        [0, 2, 3, 1, 3, 2, 1, 0],
    ]
}
