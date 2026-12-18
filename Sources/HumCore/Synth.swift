import Foundation

/// Real-time generative music synthesizer.
///
/// A 16th-note sequencer drives a Markov chord progression. Depending on the `Track`
/// it plays pads, Rhodes-style electric piano, a piano, arpeggios, a sub or plucked
/// bass, synthesized drums and vinyl crackle. The music bus is amplitude-modulated at
/// the `Mode`'s target rate. Nature sounds and the noise bed are mixed in afterwards
/// and are not modulated.
///
/// `render` runs on the audio thread and does not allocate. Control properties are plain
/// word-sized values written from the main thread and read once per buffer.
public final class Synth: @unchecked Sendable {

    // MARK: Controls (written from the UI thread)

    public var mode: Mode = .focus
    public var track: Track = .ambient
    public var nature: NatureSound = .none
    public var secondScene: NatureSound = .none
    public var thirdScene: NatureSound = .none
    public var secondLevel = 0.5, thirdLevel = 0.5
    /// Scales the modulation depth, 0...1.
    public var intensity: Double = 0.7
    public var volume: Double = 0.7
    public var musicLevel: Double = 1.0
    public var natureLevel: Double = 0.6
    /// Level of the plain noise bed, 0...1.
    public var ambience: Double = 0.15
    public var isPlaying: Bool = false
    public var arrangementSeed: UInt64
    public var transitionLevel = 1.0
    private var transitionGain = 1.0
    private var activeSeed: UInt64 = 0
    private var mix = 0
    private var barSteps: Int { activeTrack.stepsPerBar }
    private var colour: Instrument {
        let substitute = guest && sectionBar % 8 >= 4
        return Track.colours[activeTrack.rawValue][substitute ? (mix + 1) % 6 : mix]
    }
    public var sessionProgress = -1.0
    public var fadeSeconds: Double = 2.0

    /// True while any sound is coming out (including a fade-out tail).
    public var isAudible: Bool { masterGain > 0.0001 }

    public let sampleRate: Double

    // MARK: Constants

    private static let padCount = 16
    private static let noteCount = 32
    private let bodyCoefficient: Double
    private let stringStride: Int
    private let strings: UnsafeMutablePointer<Double>
    private static let tableSize = 4096
    private static let pianoSampleGain = 2.2
    private static let epSampleGain = 2.9
    private static let triad = [0, 2, 4]
    private static let melodyOffsets = [0, 1, 2, 4]
    private static let degreeWeights: [Double] = [3, 2, 1, 3, 2.5, 2.5, 1]

    // MARK: State

    private var rng: XorShift
    private var composition: XorShift
    private var motif = Motif()
    private var theme = Motif()
    private var themeAge = 0.0
    private var journeyTime = 0.0
    private var guest = false
    private var arrangement = Arrangement()
    private var shape = SessionShape(mode: .focus, progress: -1)
    private var rhythmGain = 1.0, noteGain = 1.0
    private var resolved = false
    private var echoMix = Track.ambient.echoMix
    private var masterGain = 0.0

    private var activeMode: Mode = .focus
    private var activeTrack: Track = .ambient
    private var tp: TrackParams = Track.ambient.params
    private var scale: [Int]
    private var rootMidi: Int

    // Smoothed parameters
    private var amRate: Double, amDepth = 0.0, amPhase = 0.0
    private var amNudge = 0.0              // phase error still to be corrected
    private var amSplitL: BandSplit, amSplitR: BandSplit
    private var bpm: Double, brightness: Double, reverbMix: Double
    private var noiseColor: Double, pluckDensity: Double
    private var padLevel = 1.0, bassLevel = 1.0, crackle = 0.0, wobble = 0.0, trackGain = 1.0

    // Sequencer
    private var samplesToNextStep = 0.0
    private var step = 0
    private var drumsMuted = false
    private var chordDegree = 0
    private var arpIndex = 0
    // Variety state: rotated every few bars / chords (see newBar, nextChord)
    private var drumVariant = 0, arpPattern = 0, pianoFigure = 0
    private var fillBar = false
    // Key drift: position on the circle of fifths relative to the mode's home key
    private var keyStep = 0
    private var barsUntilModulation = 0
    private var easingTrackChange = false
    private var sessionPending = true
    private var wasPlaying = false
    private let melody: UnsafeMutablePointer<Double>
    private var melodyCount = 0
    private let chord: UnsafeMutablePointer<Double>   // 4 chord-tone frequencies, ascending

    // Voices
    private let pads: UnsafeMutablePointer<Pad>
    private let notes: UnsafeMutablePointer<Note>
    private var bassFreq = 55.0, bassTarget = 55.0, bassPhase = 0.0
    private var bassEnv = 0.0, bassAtk = 1.0, bassVel = 1.0

    // Drums
    private var kickEnv = 0.0, kickPitch = 0.0, kickPhase = 0.0, kickVel = 0.0
    private var snareEnv = 0.0, snareTone = 0.0, snarePhase = 0.0, snareVel = 0.0, snareLP = 0.0
    private var hatEnv = 0.0, hatVel = 0.0, hatLP = 0.0, hatDark = 0.0, hatDecay = 0.0
    private var duck = 0.0, snareHz = 185.0

    private let warmTable: UnsafeMutablePointer<Float>

    // Filters / LFOs / noise
    private var lfoPhase = 0.0, wobPhase = 0.0
    private var padPurity = 0.0, padShimmer = 0.18, padMovement = 0.0, noteSend = 0.82
    private var padLP1 = (0.0, 0.0), padLP2 = (0.0, 0.0)
    private var noiseLP = (0.0, 0.0)
    private var pinkL = Pink(), pinkR = Pink()
    private var brownL = 0.0, brownR = 0.0
    private var crackleEnv = 0.0, crackleLP = 0.0

    // Effects
    private let echoL: DelayLine, echoR: DelayLine
    private let reverb: Reverb
    private let limiter: Limiter
    private let scenes: [NatureGen]
    private let banks: [SampleBank?] = Instrument.allCases.map { kind in
        SampledInstrument.library.first { $0.0 == kind }.map { SampleBank($0.1) }
    }

    // Coefficients
    private let padAttack: Double, padRelease: Double, bassCoef: Double, glideCoef: Double
    private let kickDecay: Double, kickPitchDecay: Double
    private let snareDecay: Double, snareToneDecay: Double
    private let hatClosed: Double, hatOpen: Double, duckDecay: Double
    private let a1500: Double, a7000: Double, a5000: Double

    // MARK: Init

    public init(sampleRate: Double, seed: UInt64? = nil) {
        let initialSeed = seed ?? UInt64.random(in: 1...UInt64.max)
        arrangementSeed = initialSeed
        _ = (Track.colours, Track.tempos, Track.tones, Track.scales, Track.routes, Track.pentatonic)
        rng = XorShift(seed: initialSeed)
        composition = XorShift(seed: initialSeed ^ 0x9E3779B97F4A7C15)
        self.sampleRate = sampleRate
        let p = Mode.focus.params
        scale = p.scale
        rootMidi = p.rootMidi
        amRate = p.amRate
        amSplitL = BandSplit(low: 200, high: 1000, sampleRate: sampleRate)
        amSplitR = amSplitL
        bpm = p.bpm
        brightness = p.brightness
        reverbMix = p.reverbMix
        noiseColor = p.noiseColor
        pluckDensity = p.pluckDensity

        pads = .allocate(capacity: Self.padCount)
        pads.initialize(repeating: Pad(), count: Self.padCount)
        bodyCoefficient = pow(2 * sin(.pi * 190 / sampleRate), 2)
        stringStride = Int(sampleRate / 35) + 2
        strings = .allocate(capacity: stringStride * Self.noteCount)
        strings.initialize(repeating: 0, count: stringStride * Self.noteCount)
        notes = .allocate(capacity: Self.noteCount)
        notes.initialize(repeating: Note(), count: Self.noteCount)
        melody = .allocate(capacity: 16)
        melody.initialize(repeating: 440, count: 16)
        chord = .allocate(capacity: 4)
        chord.initialize(repeating: 220, count: 4)

        // Warm, mellow waveform: harmonics falling off at 1/n^1.6.
        warmTable = .allocate(capacity: Self.tableSize + 1)
        var peak: Float = 0
        for i in 0...Self.tableSize {
            let x = Double(i) / Double(Self.tableSize) * 2 * .pi
            var v = 0.0
            for n in 1...8 { v += sin(Double(n) * x) / pow(Double(n), 1.6) }
            warmTable[i] = Float(v)
            peak = max(peak, abs(Float(v)))
        }
        for i in 0...Self.tableSize { warmTable[i] /= peak }

        echoL = DelayLine(capacity: Int(sampleRate * 3))
        echoR = DelayLine(capacity: Int(sampleRate * 3))
        reverb = Reverb(sampleRate: sampleRate)
        limiter = Limiter(sampleRate: sampleRate)
        scenes = [0xC0FFEE, 0xCAFE, 0xBEEF].map { NatureGen(sampleRate: sampleRate, seed: initialSeed ^ $0) }

        func coef(_ tau: Double) -> Double { 1 - exp(-1 / (tau * sampleRate)) }
        func decay(_ tau: Double) -> Double { exp(-1 / (tau * sampleRate)) }
        func lp(_ f: Double) -> Double { 1 - exp(-2 * .pi * f / sampleRate) }
        padAttack = coef(1.6)
        padRelease = coef(2.6)
        bassCoef = coef(2.0)
        glideCoef = coef(0.8)
        kickDecay = decay(0.28); kickPitchDecay = decay(0.035)
        snareDecay = decay(0.09); snareToneDecay = decay(0.05)
        hatClosed = decay(0.028); hatOpen = decay(0.11)
        duckDecay = decay(0.13)
        a1500 = lp(1500); a7000 = lp(7000); a5000 = lp(5000)
    }

    deinit {
        pads.deallocate(); notes.deallocate(); strings.deallocate(); melody.deallocate()
        chord.deallocate(); warmTable.deallocate()
    }

    /// Provide a recording for a nature scene (loaded by the host app). Until then the scene
    /// uses its synthesized version (Café is silent).
    public func setSceneSample(_ scene: NatureSound, _ sample: SceneSample, layer: Int = 0) { scenes[layer].setSample(scene, sample) }
    /// Free a scene's recording. Only call for a scene that is no longer selected.
    public func releaseSceneSample(_ scene: NatureSound, layer: Int = 0) { scenes[layer].releaseSample(scene) }
    public func hasSceneSample(_ scene: NatureSound, layer: Int = 0) -> Bool { scenes[layer].hasSample(scene) }

    /// Provide one recorded note. Once an instrument has all of its notes, they replace the
    /// synthesized version.
    public func setSample(_ instrument: SampledInstrument, midi: Int, layer: Int, _ sample: SceneSample) {
        guard let kind = SampledInstrument.library.first(where: { $0.1.prefix == instrument.prefix })?.0 else { return }
        banks[kind.rawValue]?.set(midi: midi, layer: layer, sample)
    }

    // MARK: Render

    public func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        // Snapshot controls once per buffer.
        let mp = mode.params
        let tt = track.params
        let depthTarget = mp.amDepth * clamp(intensity)
        let vol = clamp(volume)
        let musicTarget = clamp(musicLevel)
        let natureGain = clamp(natureLevel) * clamp(natureLevel)
        let natureTarget = nature
        let second = secondScene, third = thirdScene
        let gain2 = clamp(secondLevel) * clamp(secondLevel)
        let gain3 = clamp(thirdLevel) * clamp(thirdLevel)
        let firstGen = scenes[0], secondGen = scenes[1], thirdGen = scenes[2]
        let events: Double = mode == .sleep ? 0 : (mode == .meditate ? 0.5 : 1)
        firstGen.eventLevel = events; secondGen.eventLevel = events; thirdGen.eventLevel = events
        let amb = clamp(ambience)
        let gainTarget = isPlaying ? 1.0 : 0.0
        let gainStep = 1.0 / max(0.01, fadeSeconds) / sampleRate
        // Fresh key and patterns whenever playback starts from silence.
        if isPlaying && !wasPlaying && masterGain < 0.001 { sessionPending = true }
        wasPlaying = isPlaying
        // Freeze the arrangement during transport fades, even when the timer clears.
        if wasPlaying {
            shape = SessionShape(mode: mode, progress: sessionProgress)
            themeAge += Double(frames) / sampleRate
            journeyTime += Double(frames) / sampleRate
            if !shape.resolving { resolved = false }
        }

        // Glide per buffer (time constants of a few seconds).
        let k = 1 - exp(-Double(frames) / (3.0 * sampleRate))
        let blend = sessionPending && masterGain == 0 ? 1 : k
        rhythmGain += (shape.rhythm - rhythmGain) * blend
        noteGain += (shape.notes - noteGain) * blend
        transitionGain += (transitionLevel - transitionGain) * min(1, k * 4)
        let variation = Int(arrangementSeed % 6)
        let bpmTarget = min(tt.maxBpm, max(tt.minBpm, mp.bpm * tt.tempoScale * Track.tempos[variation]))
        amRate += (mp.amRate - amRate) * k
        amDepth += (depthTarget - amDepth) * min(1, k * 3)
        bpm += (bpmTarget - bpm) * k
        brightness += (min(1, mp.brightness * tt.brightness * shape.brightness * Track.tones[variation]) - brightness) * k
        reverbMix += (min(0.7, mp.reverbMix * tt.reverbScale) - reverbMix) * k
        noiseColor += (mp.noiseColor - noiseColor) * k
        pluckDensity += (mp.pluckDensity - pluckDensity) * k
        // Keep a soft harmonic bed on tracks normally carried by keys or percussion.
        let padSupport = max(0, 0.48 - tt.padLevel) * (1 - noteGain)
        padLevel += (tt.padLevel + padSupport - padLevel) * k
        bassLevel += (tt.bassLevel * (tt.bassPlucked ? 0.2 + 0.8 * rhythmGain : 1) - bassLevel) * k
        crackle += (tt.crackle * noteGain - crackle) * k
        wobble += (tt.wobble - wobble) * k
        let gain = tt.gain * track.trim(variation) * (mode == .sleep ? track.sleepGain : 1)
        trackGain += (gain - trackGain) * min(1, k * 3)

        padPurity += ((track == .drone ? 0.65 : 0) - padPurity) * k
        padShimmer += ((track == .ambient ? 0.30 : (track == .drone ? 0.04 : 0.14)) - padShimmer) * k
        padMovement += ((track == .dream ? 0.12 : 0) - padMovement) * k
        noteSend += ((track == .piano || track == .acoustic ? 0.55 : 0.82) - noteSend) * k
        echoMix += (track.echoMix - echoMix) * k
        let music = musicTarget * trackGain * transitionGain
        let sr = sampleRate
        // A whole number of pulses per beat, as close to the mode's rate as the tempo allows.
        let beatHz = bpm / 60
        let amInc = max(1, (amRate / beatHz).rounded()) * beatHz / sr
        let lfoInc = 1.0 / 47.0 / sr          // slow filter sweep, 47 s cycle
        let sixteenth = sr * 15 / bpm
        let echoTime = sixteenth * 6          // dotted quarter
        let wet = reverbMix
        let darkHats = tp.drums == .lofi || tp.drums == .downtempo
        let bassPluckDecay = exp(-1 / ((tp.drums == .house ? 0.16 : 0.45) * sr))
        let nA = 1 - exp(-2 * .pi * (900 + 3000 * brightness) / sr)

        for i in 0..<frames {
            // Sequencer (swing lengthens even 16ths, shortens odd ones)
            samplesToNextStep -= 1
            if samplesToNextStep <= 0 {
                let longStep = activeTrack == .jazz ? step % 4 < 2 : step % 2 == 0
                let sw = longStep ? 1 + tp.swing : 1 - tp.swing
                samplesToNextStep += sixteenth * sw
                tick()
            }

            // LFOs
            lfoPhase += lfoInc; if lfoPhase >= 1 { lfoPhase -= 1 }
            wobPhase += 0.55 / sr; if wobPhase >= 1 { wobPhase -= 1 }
            let cutoff = (350 + 2200 * brightness * brightness) * (1 + 0.35 * sin(2 * .pi * lfoPhase))
            let lpA = 1 - exp(-2 * .pi * cutoff / sr)
            let pitchMul = 1 + wobble * sin(2 * .pi * wobPhase)

            let padMotion = 1 - padMovement * (1 - sin(2 * .pi * lfoPhase))
            // Pads
            var padL = 0.0, padR = 0.0
            for v in 0..<Self.padCount {
                let pv = pads + v
                guard pv.pointee.active else { continue }
                let c = pv.pointee.target > pv.pointee.env ? padAttack : padRelease
                pv.pointee.env += (pv.pointee.target - pv.pointee.env) * c
                if pv.pointee.target == 0 && pv.pointee.env < 0.0005 { pv.pointee.active = false; continue }
                let f = pv.pointee.freq / sr
                pv.pointee.p1 = wrap(pv.pointee.p1 + f * 0.9960)   // −7 cents
                pv.pointee.p2 = wrap(pv.pointee.p2 + f * 1.0040)   // +7 cents
                pv.pointee.p3 = wrap(pv.pointee.p3 + f * 2.0010)   // shimmer octave
                let a = table(pv.pointee.p1) * (1 - padPurity) + sin(2 * .pi * pv.pointee.p1) * padPurity
                let b = table(pv.pointee.p2) * (1 - padPurity) + sin(2 * .pi * pv.pointee.p2) * padPurity
                let s = sin(2 * .pi * pv.pointee.p3) * padShimmer
                let e = pv.pointee.env * 0.075 * padMotion
                padL += (a + 0.55 * b + s) * e
                padR += (b + 0.55 * a + s) * e
            }
            padLP1.0 += (padL - padLP1.0) * lpA; padLP2.0 += (padLP1.0 - padLP2.0) * lpA
            padLP1.1 += (padR - padLP1.1) * lpA; padLP2.1 += (padLP1.1 - padLP2.1) * lpA
            duck *= duckDecay
            let padGain = padLevel * (1 - 0.55 * duck)

            // Bass
            if tp.bassPlucked {
                bassFreq = bassTarget
                bassEnv *= bassPluckDecay
                bassAtk += (1 - bassAtk) * 0.01
            } else {
                bassFreq += (bassTarget - bassFreq) * glideCoef
                bassEnv += (1 - bassEnv) * bassCoef
                bassAtk = 1; bassVel += (1 - bassVel) * bassCoef
            }
            bassPhase = wrap(bassPhase + bassFreq / sr)
            let be = bassEnv * bassAtk
            let bass = (sin(2 * .pi * bassPhase) + 0.18 * sin(4 * .pi * bassPhase)
                        + 0.12 * be * sin(6 * .pi * bassPhase)) * 0.11 * bassLevel * be * bassVel

            // Notes (bells, electric piano, piano, arpeggio)
            var nL = 0.0, nR = 0.0
            for v in 0..<Self.noteCount {
                let nv = notes + v
                guard nv.pointee.active else { continue }
                if nv.pointee.delay > 0 { nv.pointee.delay -= 1; continue }
                nv.pointee.env *= nv.pointee.decay
                nv.pointee.atk += (1 - nv.pointee.atk) * nv.pointee.atkCoef
                let env = nv.pointee.env
                if env < 0.0003 { nv.pointee.active = false; continue }
                if nv.pointee.sample >= 0 {
                    // Recorded note, repitched with linear interpolation.
                    let kind = nv.pointee.kind
                    let slot = banks[kind.rawValue]!.slots + nv.pointee.sample
                    let i = Int(nv.pointee.samplePos)
                    guard i >= 0, i + 1 < slot.pointee.count, let l = slot.pointee.l, let r = slot.pointee.r else {
                        nv.pointee.active = false; continue
                    }
                    let f = nv.pointee.samplePos - Double(i)
                    var window = 1.0
                    if nv.pointee.grainStep > 0 {
                        let phase = nv.pointee.grainPhase
                        if phase >= 1 { nv.pointee.active = false; continue }
                        window = 0.5 - 0.5 * cos(2 * .pi * phase)
                        nv.pointee.grainPhase += nv.pointee.grainStep
                    }
                    let g = window * env * nv.pointee.amp * (kind == .piano ? Self.pianoSampleGain : kind == .ep ? Self.epSampleGain : 3.2) / 32768
                    nL += (Double(l[i]) + (Double(l[i + 1]) - Double(l[i])) * f) * g * (1 - nv.pointee.pan) * 2
                    nR += (Double(r[i]) + (Double(r[i + 1]) - Double(r[i])) * f) * g * nv.pointee.pan * 2
                    nv.pointee.samplePos += nv.pointee.sampleStep * pitchMul
                    continue
                }
                nv.pointee.phase = wrap(nv.pointee.phase + nv.pointee.freq * pitchMul / sr)
                let ph = 2 * .pi * nv.pointee.phase
                var s: Double
                switch nv.pointee.kind {
                case .bell:
                    s = sin(ph) + 0.3 * env * sin(2 * ph) + 0.08 * env * sin(3 * ph)
                case .ep:
                    let tine = env * env
                    let strike = nv.pointee.strike
                    s = sin(ph + (0.18 + strike * tine) * sin(2 * ph))
                        + 0.18 * strike * tine * tine * sin(7 * ph)
                case .piano:
                    nv.pointee.partial = wrap(nv.pointee.partial + nv.pointee.freq * pitchMul * 1.004 / sr)
                    let upper = 2 * .pi * nv.pointee.partial
                    let felt = env * env
                    s = sin(ph) + 0.32 * felt * sin(2 * ph)
                        + nv.pointee.strike * felt * (0.23 * sin(3 * upper) + 0.10 * felt * sin(5 * upper))
                    s += 0.18 * nv.pointee.strike * nv.pointee.hammer * rng.nextBipolar()
                    nv.pointee.hammer *= nv.pointee.hammerDecay
                case .analog:
                    s = 0.6 * table(nv.pointee.phase) + 0.4 * sin(ph + 1.8 * env * sin(ph))
                case .kalimba:
                    s = sin(ph) + env * env * (0.32 * sin(5.92 * ph) + 0.14 * sin(3 * ph))
                case .vibraphone:
                    s = (sin(ph) + 0.19 * env * sin(4 * ph)) * (0.84 + 0.16 * sin(2 * .pi * wobPhase * 9))
                case .brush:
                    s = rng.nextBipolar() * (0.5 + 0.5 * sin(.pi * env))
                case .steel:
                    s = sin(ph) + env * (0.35 * sin(2 * ph) + 0.24 * sin(3 * ph) + 0.13 * sin(6 * ph))
                case .felt:
                    s = sin(ph) + 0.17 * env * sin(2 * ph) + 0.09 * env * sin(3 * ph)
                case .wurli:
                    s = sin(ph + 0.7 * env * sin(2 * ph)) + 0.21 * env * sin(2 * ph)
                case .nylon:
                    let line = strings + v * stringStride
                    let i = nv.pointee.stringIndex
                    let j = i + 1 == nv.pointee.stringLength ? 0 : i + 1
                    let current = line[i]
                    let filtered = 0.5 * (current + line[j])
                    let tuned = nv.pointee.allpass * filtered + nv.pointee.previousInput
                        - nv.pointee.allpass * nv.pointee.previousOutput
                    nv.pointee.previousInput = filtered
                    nv.pointee.previousOutput = tuned
                    line[i] = 0.997 * tuned
                    nv.pointee.stringIndex = j
                    nv.pointee.body += nv.pointee.bodyVelocity
                    nv.pointee.bodyVelocity = 0.994 * nv.pointee.bodyVelocity
                        + bodyCoefficient * (current * 0.18 - nv.pointee.body)
                    s = current + nv.pointee.body * 0.24
                case .shaker, .bongo:
                    s = nv.pointee.kind == .shaker ? rng.nextBipolar() : sin(ph)
                case .bass, .cello, .viola, .flute, .reed, .harp, .wood, .organ, .upright:
                    s = sin(ph) + 0.2 * env * sin(2 * ph)
                case .arp:
                    s = 0.65 * table(nv.pointee.phase) * (0.4 + 0.6 * env) + 0.35 * sin(ph)
                }
                s *= env * nv.pointee.atk * nv.pointee.amp
                nL += s * (1 - nv.pointee.pan)
                nR += s * nv.pointee.pan
            }
            // Played instruments sit forward of the pads: +4 dB, and +7 dB for the quieter guitar.
            let lift = (activeTrack == .acoustic ? 2.24 : 1.6) * noteGain
            nL *= lift; nR *= lift
            // Ping-pong echo on notes
            let dL = echoL.read(echoTime), dR = echoR.read(echoTime)
            echoL.write(Float((nL + nR) * 0.5 + dR * 0.4))
            echoR.write(Float(dL * 0.4))
            nL += dL * echoMix; nR += dR * echoMix

            // Drums
            var drL = 0.0, drR = 0.0
            if kickEnv > 0.0001 {
                kickPitch *= kickPitchDecay
                kickPhase = wrap(kickPhase + (45 + 115 * kickPitch) / sr)
                let kk = sin(2 * .pi * kickPhase) * kickEnv * kickVel * 0.42
                kickEnv *= kickDecay
                drL += kk; drR += kk
            }
            if snareEnv > 0.0001 {
                let n = rng.nextBipolar()
                snareLP += (n - snareLP) * a1500
                snarePhase = wrap(snarePhase + snareHz / sr)
                let sn = ((n - snareLP) * 0.6 * snareEnv + sin(2 * .pi * snarePhase) * 0.45 * snareTone)
                    * snareVel * 0.2
                snareEnv *= snareDecay; snareTone *= snareToneDecay
                drL += sn * 0.9; drR += sn
            }
            if hatEnv > 0.0001 {
                let n = rng.nextBipolar()
                hatLP += (n - hatLP) * a7000
                var h = n - hatLP
                if darkHats { hatDark += (h - hatDark) * a5000; h = hatDark * 1.6 }
                h *= hatEnv * hatVel * 0.07
                hatEnv *= hatDecay
                drL += h * 0.8; drR += h * 1.1
            }

            drL *= rhythmGain
            drR *= rhythmGain

            // Vinyl crackle
            if crackle > 0.01 && rng.nextUnit() < crackle * 9 / sr {
                crackleEnv = (0.15 + 0.85 * pow(rng.nextUnit(), 3)) * (rng.nextUnit() < 0.5 ? -1 : 1)
            }
            crackleLP += (crackleEnv - crackleLP) * 0.5
            let crack = (crackleEnv - crackleLP) * 0.06 * crackle
            crackleEnv *= 0.6

            // Dry music bus → reverb (drums get only a small send)
            let dryL = padLP2.0 * padGain + bass + nL
            let dryR = padLP2.1 * padGain + bass + nR
            let (revL, revR) = reverb.process(dryL - nL * (1 - noteSend) + drL * 0.25,
                                              dryR - nR * (1 - noteSend) + drR * 0.25)
            var musL = dryL * (1 - wet * 0.6) + revL * wet * 1.4 + drL
            var musR = dryR * (1 - wet * 0.6) + revR * wet * 1.4 + drR

            // Gentle symmetric saturation rounds music transients before modulation.
            // Keep field recordings and the independent noise bed clean.
            musL /= sqrt(1 + 0.55 * musL * musL)
            musR /= sqrt(1 + 0.55 * musR * musR)

            // Amplitude modulation (raised-cosine dips), applied to 200 Hz–1 kHz only so that
            // bass, hats and sparkle don't flutter. With no dip the bands sum back to a flat response.
            let correction = amNudge * amInc   // spread over about one pulse
            amNudge -= correction
            amPhase += amInc + correction
            if amPhase >= 1 { amPhase -= 1 } else if amPhase < 0 { amPhase += 1 }
            let dip = amDepth * 0.5 * (1 - cos(2 * .pi * amPhase))
            let splitL = amSplitL.process(musL), splitR = amSplitR.process(musR)
            musL = (splitL.all - splitL.mid * dip + crack) * music
            musR = (splitR.all - splitR.mid * dip + crack) * music

            // Noise bed
            let wl = rng.nextBipolar(), wr = rng.nextBipolar()
            brownL = (brownL + 0.02 * wl) / 1.02
            brownR = (brownR + 0.02 * wr) / 1.02
            let noL = pinkL.next(wl) * 0.11 * (1 - noiseColor) + brownL * 3.2 * noiseColor
            let noR = pinkR.next(wr) * 0.11 * (1 - noiseColor) + brownR * 3.2 * noiseColor
            noiseLP.0 += (noL - noiseLP.0) * nA
            noiseLP.1 += (noR - noiseLP.1) * nA
            let noiseGain = amb * amb * 0.35

            // Nature (unmodulated)
            var natL = 0.0, natR = 0.0
            firstGen.process(natureTarget, &natL, &natR)
            var l2 = 0.0, r2 = 0.0, l3 = 0.0, r3 = 0.0
            secondGen.process(second, &l2, &r2)
            thirdGen.process(third, &l3, &r3)
            natL = natL * natureGain + l2 * gain2 + l3 * gain3
            natR = natR * natureGain + r2 * gain2 + r3 * gain3

            // Master fade
            if masterGain < gainTarget { masterGain = min(gainTarget, masterGain + gainStep) }
            else if masterGain > gainTarget { masterGain = max(gainTarget, masterGain - gainStep) }
            let g = masterGain * masterGain * vol * vol * 1.6

            let (outL, outR) = limiter.process((musL + noiseLP.0 * noiseGain + natL) * g,
                                               (musR + noiseLP.1 * noiseGain + natR) * g)
            left[i] = Float(outL)
            right[i] = Float(outR)
        }
    }

    // MARK: Sequencer

    private var entranceGain: Double { easingTrackChange && step < 16 ? 0.35 + 0.65 * Double(step) / 16 : 1 }
    private var sectionBars: Int { activeTrack == .drone ? 32 : (activeTrack == .acoustic || activeTrack == .pulse ? 8 : 16) }
    private var sectionBar: Int { (step / barSteps) % sectionBars }
    private var part: Arrangement.Part { arrangement.part }
    private var partBars: Int { max(16, sectionBars) }
    private var partBar: Int { (step / barSteps) % partBars }
    private var easedOff: Bool { part == .breath || (part == .build && partBar < partBars / 2) }
    /// Tracks without drums ease off by playing less instead.
    private var handsResting: Bool { tp.drums == .none && easedOff }
    private var thinning: Bool {
        part == .full && (sectionBars / 2..<(sectionBars * 3 / 4)).contains(sectionBar)
    }
    /// Drums ease off (soft kick and hats, no snare) for a breath section and return halfway through the build.
    private var drumsResting: Bool { easedOff }
    private var melodyResting: Bool { thinning || handsResting || (part == .build && partBar < partBars / 4) }

    private func tick() {
        // Switch mode/track right away instead of waiting for the next chord boundary.
        if mode != activeMode || track != activeTrack || arrangementSeed != activeSeed || sessionPending { step = 0 }
        if step % (barSteps * tp.chordBars) == 0 { nextChord() }
        let s = step % barSteps
        if s == 0 {
            newBar()
            // Realign the pulse to the downbeat, gradually so it doesn't click.
            amNudge = amPhase < 0.5 ? -amPhase : 1 - amPhase
        }

        let sparsePlaying = thinning || handsResting || noteGain < 0.65
        if noteGain > 0.001 && (!sparsePlaying || s % 8 == 0) {
            switch tp.chordInst {
            case .ep: compEP(s)
            case .piano: compPiano(s)
            case .nylon: fingerpick(s)
            default: break
            }
        }
        if noteGain > 0.001 { playStyle(s, sparse: sparsePlaying) }
        if tp.arp && noteGain > 0.001 && (!sparsePlaying || s % 2 == 0) { arpeggiate(s) }

        if let inst = tp.melodyInst, !melodyResting, noteGain > 0.35 {
            // Eight-bar phrase: a two-bar statement, a rest, then an answer with a new ending.
            let phraseBar = sectionBar % 8
            if phraseBar % 4 < 2 {
                let position = (phraseBar % 4) * barSteps + s
                let answering = phraseBar >= 4
                let sparse = activeMode == .sleep || activeTrack == .drone
                for n in 0..<(sparse ? 1 : motif.count) where Int(motif.steps[n]) * barSteps / 16 == position {
                    let ending = answering && n >= motif.count - 2
                    let lead = activeTrack == .ambient || activeTrack == .drone ? colour : inst
                    triggerMelody(lead, offset: Int(ending ? motif.endings[n] : motif.offsets[n]))
                }
            }
        }

        if rhythmGain > 0.001 { drums(s) }
        if tp.bassPlucked { pluckBass(s) }
        step += 1
    }

    private func newBar() {
        if step == 0 {
            journeyTime = 0
            guest = false
            arrangement = Arrangement()
            motif = Motif(using: &composition)
            theme = motif
            themeAge = 0
        } else {
            if partBar == 0 { arrangement.advance(using: &composition) }
            if sectionBar == 0 {
                // A related instrument takes selected phrases in the middle of a 24–36 minute cycle.
                let cycle = 1440 + Double(activeSeed % 721)
                let stage = journeyTime.truncatingRemainder(dividingBy: cycle) / cycle
                guest = stage > 0.27 && stage < 0.79 && !shape.resolving
                // Recall the opening rhythm against the current harmony with a new cadence.
                if themeAge >= 540 && part == .full && noteGain > 0.65 {
                    motif = theme
                    let last = motif.count - 1
                    motif.offsets[last] += theme.offsets[last] < 5 ? 1 : -1
                    motif.endings[motif.count - 2] = 2
                    themeAge = 0
                } else if (step / barSteps / sectionBars) % 2 == 0 {
                    motif = Motif(using: &composition)
                }
            }
        }
        if sectionBar % 4 == 0 {
            drumVariant = (drumVariant + Int.random(in: 1..<DrumPatterns.variantCount, using: &composition)) % DrumPatterns.variantCount
            arpPattern = (arpPattern + Int.random(in: 1..<ArpPatterns.orders.count, using: &composition)) % ArpPatterns.orders.count
            arpIndex = 0
            pianoFigure = (pianoFigure + Int.random(in: 1..<PianoPatterns.figures.count, using: &composition)) % PianoPatterns.figures.count
        }
        fillBar = activeMode != .sleep && !thinning && sectionBar % 4 == 3
            && composition.nextUnit() < 0.45
        drumsMuted = thinning && tp.drums != .house && sectionBar % 2 == 0
    }

    private func nextChord() {
        let changed = activeMode != mode || activeTrack != track || arrangementSeed != activeSeed || sessionPending
        if shape.resolving && resolved && !changed { return }
        resolved = shape.resolving
        if changed {
            easingTrackChange = !sessionPending
            drumVariant = 0; arpPattern = 0; pianoFigure = 0
            activeSeed = arrangementSeed
            mix = Int(activeSeed % 6)
            composition = XorShift(seed: activeSeed ^ 0x9E3779B97F4A7C15)
            keyStep = mode == .sleep ? 0 : Int.random(in: -1...1, using: &composition)
            sessionPending = false
            activeMode = mode
            activeTrack = track
            tp = track.params
            let p = mode.params
            scale = mix == 0 ? p.scale : Track.scales[(mix - 1 + mode.rawValue) % 5]
            if activeTrack == .tokyo { scale = Track.scales[1] }
            rootMidi = p.rootMidi + Self.keyOffset(keyStep)
            barsUntilModulation = modulationInterval()
            chordDegree = 0
            drumsMuted = false
        } else {
            barsUntilModulation -= tp.chordBars
            if resolved || sectionBar == 0 || sectionBar == sectionBars - tp.chordBars {
                chordDegree = 0
            } else if activeTrack.rawValue >= Track.berlin.rawValue {
                let route = Track.routes[activeTrack.rawValue - Track.berlin.rawValue]
                let index = (sectionBar / tp.chordBars + (mix / 2) * 2) % route.count
                chordDegree = isDiminished(route[index]) ? 0 : route[index]
            } else {
                // Keep the existing voicing and pad envelopes on a held chord.
                let hold = activeTrack == .drone ? 0.72 : (activeTrack == .ambient ? 0.34 : 0.18)
                guard composition.nextUnit() >= hold else { return }
                chordDegree = pickNextDegree()
            }
            if !resolved && sectionBar == 0 && barsUntilModulation <= 0 && activeMode != .sleep {
                // Modulate by a fifth: six of seven scale notes stay shared with the old key.
                keyStep += keyStep >= 2 ? -1 : (keyStep <= -2 ? 1 : (composition.nextUnit() < 0.5 ? -1 : 1))
                rootMidi = mode.params.rootMidi + Self.keyOffset(keyStep)
                barsUntilModulation = modulationInterval()
            }
        }
        let previous = (chord[0], chord[1], chord[2], chord[3])
        for v in 0..<Self.padCount where pads[v].active { pads[v].target = 0 }

        // Chord tones: root, 3rd, 5th plus 7th or 9th, voiced into a mid register.
        let extra = composition.nextUnit() < 0.5 ? 6 : 8
        // Occasionally suspend the chord (4th instead of 3rd) for a more open sound.
        let sus = !resolved && activeMode != .sleep && composition.nextUnit() < 0.15
        let low = rootMidi + 2, high = rootMidi + 17
        for k in 0..<4 {
            let degreeOffset = k == 1 && sus ? 3 : (k < 3 ? Self.triad[k] : extra)
            var m = noteMidi(chordDegree + degreeOffset)
            while m < low { m += 12 }
            while m >= high { m -= 12 }
            let f = midiToHz(Double(m))
            chord[k] = f
        }
        sortAscending(chord, 4)
        if !changed {
            // Compare close inversions against the previous voicing.
            let low = midiToHz(Double(rootMidi - 3))
            let high = midiToHz(Double(rootMidi + 23))
            var bestCost = Double.infinity
            var best = (chord[0], chord[1], chord[2], chord[3])
            for k in 0..<4 { chord[k] *= 0.5 }
            for _ in 0..<9 {
                let cost = abs(log2(chord[0] / previous.0)) + abs(log2(chord[1] / previous.1))
                    + abs(log2(chord[2] / previous.2)) + abs(log2(chord[3] / previous.3))
                if chord[0] >= low && chord[3] <= high && cost < bestCost {
                    bestCost = cost
                    best = (chord[0], chord[1], chord[2], chord[3])
                }
                chord[0] *= 2
                sortAscending(chord, 4)
            }
            (chord[0], chord[1], chord[2], chord[3]) = best
        }
        for k in 0..<4 {
            let f = chord[k]
            if let voice = (0..<Self.padCount).first(where: {
                pads[$0].active && pads[$0].target == 0 && abs(pads[$0].freq - f) < 0.01
            }) {
                pads[voice].target = 1
            } else {
                startPad(f)
            }
        }

        bassTarget = bassHz(chordDegree)

        // Melody candidates: chord tones + 9th across two octaves above the pads.
        melodyCount = 0
        for octave in 0..<2 {
            for off in Self.melodyOffsets {
                if sus && off == 2 { continue }   // would grind against the suspended 4th
                var m = noteMidi(chordDegree + off)
                while m < rootMidi + 12 { m += 12 }
                m += 12 * octave
                melody[melodyCount] = midiToHz(Double(m))
                melodyCount += 1
            }
        }
        sortAscending(melody, melodyCount)
    }

    private func pickNextDegree() -> Int {
        // Weighted choice among non-diminished diatonic triads, never repeating.
        let weights = Self.degreeWeights
        var total = 0.0
        for d in 0..<7 where d != chordDegree && !isDiminished(d) { total += weights[d] }
        var r = composition.nextUnit() * total
        for d in 0..<7 where d != chordDegree && !isDiminished(d) {
            r -= weights[d]
            if r <= 0 { return d }
        }
        return 0
    }

    private func isDiminished(_ degree: Int) -> Bool {
        noteMidi(degree + 4) - noteMidi(degree) == 6
    }

    // MARK: Parts

    /// Accents in sixteenths. The chamber waltz groups 12 as 4+4+4,
    /// while Organic groups the same span as 6+6.
    private func playStyle(_ s: Int, sparse: Bool) {
        let bar = sectionBar
        let voice = colour
        let beat = rhythmGain * (easedOff ? 0.48 : 1)
        let i = PianoPatterns.figures[pianoFigure][s / 2]
        let root = bassHz(chordDegree)
        func play(_ kind: Instrument, _ hz: Double, _ volume: Double, _ decay: Double, _ pan: Double = 0.5) {
            startNote(kind, hz, amp: volume, tau: decay, delay: 0, pan: pan)
        }
        func stab(_ level: Double, _ decay: Double) {
            for j in 1...3 { play(voice, chord[j], level, decay, 0.23 + Double(j) * 0.13) }
        }
        let busy = !sparse && activeMode != .sleep && (mix != 4 || bar % 2 == 0)
        switch activeTrack {
        case .berlin:
            if s % 2 == 0 || (busy && (s == 3 || s == 11)) {
                let index = (s + bar % 4 + mix) % 7
                play(voice, chord[index % 4] * (index >= 4 ? 2 : 1), s % 4 == 0 ? 0.06 : 0.034, 0.105, 0.32 + Double(index) * 0.06)
            }
        case .jazz:
            if s % 4 == 0 && (busy || s == 0) {
                play(.bass, s == 0 ? root : chord[(s / 4 + bar) % 3] * 0.5, 0.105, 0.45)
            }
            if s == 0 || (busy && (s == 6 || (s == 14 && bar % 2 == 1))) { stab(0.048, 0.55) }
            if s == 4 || s == 12 { play(.brush, 170, 0.041 * beat, 0.145, 0.38) }
            if busy && s % 4 == 2 { play(.shaker, 230, 0.026 * beat, 0.12, 0.68) }
        case .classical:
            if s == 0 { play(.cello, root * 2, 0.05, 0.94, 0.36) }
            if s % 4 == 0 || (busy && s % 2 == 0) {
                play(voice, chord[i] * (s == 0 ? 0.5 : 1), s % 4 == 0 ? 0.069 : 0.038, 1.1, 0.62)
            }
        case .tape:
            if s == 0 || (busy && s == 11 && bar % 2 == 1) { stab(0.045, 1.2) }
            if busy && s == 6 { play(.felt, chord[1] * 2, 0.034, 0.55, 0.3) }
        case .tokyo:
            if s == 0 || s == 8 || (busy && (s == 3 || s == 6 || s == 14)) {
                let index = Track.pentatonic[(i + bar + mix) % 5]
                play(voice, midiToHz(Double(rootMidi + index + (s == 14 ? 12 : 0))), 0.075, 1.25, 0.34 + Double(i) * 0.1)
            }
        case .space:
            // Scatter overlapping, windowed fragments of sustained notes across the stereo field.
            if busy || s % 4 == 0 {
                startNote(.organ, chord[i] * (s % 3 == 0 ? 2 : 1), amp: 0.027, tau: 2,
                          delay: 0, pan: 0.1 + 0.8 * composition.nextUnit(), grain: true)
            }
            if s == 0 && bar % 2 == 0 { play(voice, chord[i], 0.043, 2.8, 0.38) }
            if busy && s == 10 && bar % 4 == 1 { play(.viola, chord[3], 0.025, 1.9, 0.73) }
        case .organic:
            if s % 6 == 0 || (busy && (s == 2 || s == 5 || s == 9)) {
                play(voice, chord[i], 0.088, 0.51, 0.32 + Double(i) * 0.11)
            }
            if s % 6 == 0 || (busy && s == 10) { play(.bongo, s == 0 ? 196 : 275, 0.092 * beat, 0.26, 0.44) }
            if busy && s % 2 == 0 { play(.shaker, 255, 0.041 * beat, 0.14, 0.74) }
        case .dub:
            if s % 4 == 2 && (busy || s == 6) { stab(0.055, 0.115) }
            if busy && s == 13 && bar % 2 == 0 { play(.bongo, 320, 0.06 * beat, 0.18, 0.26) }
        case .library:
            if s == 0 { play(.cello, root * 2, 0.055, 1.55, 0.32) }
            if s == 4 || (busy && s == 10) { play(voice, chord[i], 0.049, 0.82, 0.65) }
            if busy && s % 4 == 2 { play(.harp, chord[3 - i], 0.046, 0.82, 0.46) }
        case .glitch:
            if s % 4 == 0 || (busy && composition.nextUnit() < 0.42) {
                play(voice, chord[i] * (s % 3 == 0 ? 2 : 1), 0.065, s % 4 == 0 ? 0.24 : 0.047, composition.nextUnit() * 0.7 + 0.15)
                if busy { play(.shaker, 220 + 190 * composition.nextUnit(), 0.049 * beat, 0.032, 0.64) }
            }
        case .nordic:
            if s == 0 { play(.cello, chord[0], 0.041, 1.7, 0.3) }
            if s == 0 || (busy && (s == 6 || s == 12) && bar % 2 == 0) {
                play(voice, chord[i] * (s == 6 ? 2 : 1), 0.072, 2.3, 0.61)
            }
        case .bossa:
            if s == 0 || s == 8 { play(.bass, s == 0 ? root : root * 1.498, 0.1, 0.51) }
            if s == 0 || s == 10 || (busy && (s == 3 || s == 6 || s == 14)) { stab(0.042, 0.32) }
            if busy && s % 2 == 0 { play(.shaker, 240, (s % 4 == 2 ? 0.045 : 0.022) * beat, 0.12, 0.66) }
        case .lofi:
            if mix == 5 && s == 12 && busy {
                startNote(.ep, chord[2], amp: 0.045, tau: 2, delay: 0, pan: 0.64, grain: true)
            }
            if mix == 4 && s % 8 == 0 { play(.bass, root, 0.064, 0.5) }
            if mix == 1 && s % 8 == 4 { play(.brush, 160, 0.034 * beat, 0.14) }
        default: break
        }
        // An answering part occupies the spaces between statements.
        if busy && bar % 8 == 6 && (s == 0 || s == 6) && activeTrack != .drone {
            play(Track.colours[activeTrack.rawValue][(mix + 2) % 6], chord[3 - i], 0.031, 0.8, 0.69)
        }
    }

    /// Rhodes comping: strummed chord on the downbeat, occasional pushed stabs.
    private func compEP(_ s: Int) {
        let strum = Int(sampleRate * 0.014)
        let downbeat = activeTrack == .lofi && sectionBar % 4 == 2 ? 2 : 0
        if s == downbeat && (activeTrack != .downtempo || sectionBar % 2 == 0) {
            for k in 0..<4 {
                startNote(colour, chord[k], amp: 0.05 * (0.8 + 0.2 * composition.nextUnit()),
                          tau: 2.4, delay: k * strum, pan: 0.35 + 0.1 * Double(k))
            }
        } else if activeMode != .sleep && activeTrack != .downtempo && (s == 7 || s == 10) && composition.nextUnit() < 0.3 {
            for k in 1..<4 {
                startNote(colour, chord[k], amp: 0.03, tau: 1.2, delay: (k - 1) * strum, pan: 0.4 + 0.08 * Double(k))
            }
        }
    }

    /// Broken-chord piano figure on 8th notes; sparser in calmer modes.
    private func compPiano(_ s: Int) {
        guard s % 2 == 0 else { return }
        if s == 0 {
            startNote(colour, chord[0] / 2, amp: 0.07, tau: 3.0, delay: 0, pan: 0.45)
        }
        let p: Double = s == 0 ? 1 : (s % 4 == 0 ? 0.45 + pluckDensity : pluckDensity * 0.9)
        guard composition.nextUnit() < p else { return }
        if activeTrack == .piano && sectionBar % 4 == 3 && s >= 8 { return }
        let offset = activeTrack == .chill ? sectionBar % 2 : 0
        let idx = PianoPatterns.figures[pianoFigure][(s / 2 + offset) % 8]
        let f = chord[idx] * (activeMode != .sleep && s >= 8 && composition.nextUnit() < 0.3 ? 2 : 1)
        startNote(colour, f, amp: 0.05 * (0.7 + 0.3 * composition.nextUnit()), tau: 2.6, delay: 0,
                  pan: 0.35 + 0.3 * Double(idx) / 3)
    }

    private func fingerpick(_ s: Int) {
        let calm = activeMode == .sleep || activeMode == .meditate
        let alternating = sectionBar % 4 < 2
        if s == 0 || (alternating && s == 8) {
            let bass = s == 0 ? chord[0] / 2 : chord[2] / 2
            startNote(colour, bass, amp: 0.075, tau: 1.4, delay: 0, pan: 0.43)
        }
        guard s > 0, s % 2 == 0, !calm || s % 4 == 0 else { return }
        guard !alternating || s % 4 == 0 else { return }
        let tone = PianoPatterns.figures[pianoFigure][s / 2]
        startNote(colour, chord[tone], amp: s % 4 == 0 ? 0.075 : 0.048,
                  tau: 1.1, delay: 0, pan: 0.35 + 0.1 * Double(tone))
    }

    /// 16th-note arpeggio over the chord, two octaves, up/down.
    private func arpeggiate(_ s: Int) {
        let order = ArpPatterns.orders[arpPattern]
        let i = order[arpIndex % order.count]
        arpIndex += 1
        if s % 4 != 0 && composition.nextUnit() > ArpPatterns.density[arpPattern] { return }
        let f = chord[i % 4] * (i >= 4 && activeMode != .sleep ? 2 : 1)
        startNote(colour, f, amp: s % 4 == 0 ? 0.045 : 0.03, tau: 0.17, delay: 0,
                  pan: arpIndex % 2 == 0 ? 0.35 : 0.65)
    }

    private func drums(_ s: Int) {
        let kit = tp.drums.rawValue
        guard kit != 0, !drumsMuted else { return }
        let downtempo = tp.drums == .downtempo
        var kv = downtempo ? (s == 0 ? 0.72 : (s == 7 || s == 10 ? 0.43 : 0))
            : DrumPatterns.kick[kit][drumVariant][s]
        var sv = downtempo ? (s == 12 ? 0.38 : 0) : DrumPatterns.snare[kit][drumVariant][s]
        var hv = downtempo ? (s == 2 || s == 9 || s == 14 ? 0.28 : 0)
            : DrumPatterns.hat[kit][drumVariant][s]
        if fillBar && s >= 12 {
            // Rising snare/hat flurry on the last beat of every fourth bar (sometimes).
            if tp.drums == .house || s != 13 { sv = max(sv, 0.25 + 0.1 * Double(s - 12)) }
            if hv == 0 { hv = 0.3 }
        }
        if tp.drums == .lofi {
            if s == 7 && composition.nextUnit() < 0.25 { kv = 0.5 }      // ghost kick
            if s == 15 && composition.nextUnit() < 0.2 { sv = 0.3 }      // ghost snare
            if hv == 0 && composition.nextUnit() < 0.12 { hv = 0.2 }     // ghost hat
        }
        if activeTrack == .lofi && mix == 1 { sv = 0; hv *= 0.45 }
        if activeTrack == .lofi && mix == 5 { kv *= 0.6; sv *= 0.35; hv *= 0.25 }
        if drumsResting { kv *= 0.55; sv = 0; hv *= 0.6 }
        if activeTrack == .chill { kv *= 0.82; sv *= 0.64; hv *= 0.55 }
        if activeMode == .sleep { kv *= 0.55; sv *= 0.35; hv *= 0.25 }
        let gain = entranceGain
        if kv > 0 {
            kickEnv = 1; kickPitch = 1; kickPhase = 0; kickVel = kv * gain * (0.93 + 0.1 * composition.nextUnit())
            if tp.drums == .house { duck = rhythmGain }
        }
        if sv > 0 {
            snareHz = 178 + 10 * sv + 4 * composition.nextBipolar()
            snareEnv = 1; snareTone = 1
            snareVel = sv * gain * (0.88 + 0.18 * composition.nextUnit())
        }
        if hv > 0 {
            hatEnv = 1; hatVel = hv * gain * (0.7 + 0.35 * composition.nextUnit())
            hatDecay = tp.drums == .house && DrumPatterns.houseOpen[s] ? hatOpen : hatClosed
        }
    }

    private func pluckBass(_ s: Int) {
        let root = bassHz(chordDegree)
        var f = 0.0, vel = 1.0
        switch tp.drums {
        case .lofi:
            if s == 0 { f = root }
            else if s == 10 { f = composition.nextUnit() < 0.5 ? root : root * 1.4983; vel = 0.8 }
            else if s == 7 && composition.nextUnit() < 0.25 { f = root; vel = 0.5 }
        case .house:
            if s % 4 == 2 { f = s == 14 && composition.nextUnit() < 0.4 ? root * 2 : root }
        case .downtempo:
            if s == 0 || s == (sectionBar % 2 == 0 ? 10 : 7) {
                f = s == 7 ? root * 1.4983 : root
                vel = s == 0 ? 0.85 : 0.6
            }
        case .none:
            if s == 0 { f = root }
        }
        guard f > 0 else { return }
        bassTarget = f; bassEnv = 1; bassAtk = 0
        bassVel = s == 0 ? vel : vel * rhythmGain
    }

    private func triggerMelody(_ inst: Instrument, offset: Int) {
        guard melodyCount > 0 else { return }
        let index = min(melodyCount - 1, offset)
        let velocity = min(1, 0.45 + 1.5 * pluckDensity * tp.melodyDensity)
        let amp: Double, tau: Double
        switch inst {
        case .bell: amp = 0.06 + composition.nextUnit() * 0.05; tau = 0.5 + composition.nextUnit() * 1.1
        case .ep: amp = 0.045; tau = 1.6
        case .piano: amp = 0.05 + composition.nextUnit() * 0.02; tau = 2.2
        case .arp: amp = 0.04; tau = 0.3
        case .nylon: amp = 0.06; tau = 0.95
        case .flute, .reed, .viola, .cello: amp = 0.033; tau = 0.62
        default: amp = 0.055; tau = 1.1
        }
        let pitch = activeTrack == .tokyo
            ? midiToHz(Double(rootMidi + 12 + Track.pentatonic[index % 5])) : melody[index]
        startNote(inst, pitch, amp: amp * velocity, tau: tau, delay: 0, pan: 0.2 + composition.nextUnit() * 0.6)
    }

    private func startNote(_ kind: Instrument, _ freq: Double, amp: Double, tau: Double, delay: Int, pan: Double, grain: Bool = false) {
        let v = (0..<Self.noteCount).first(where: { !notes[$0].active })
            ?? (0..<Self.noteCount).min(by: { notes[$0].env < notes[$1].env })!
        let atkCoef: Double
        switch kind {
        case .bell: atkCoef = 0.004
        case .ep, .arp: atkCoef = 0.01
        case .piano: atkCoef = 0.008
        case .nylon: atkCoef = 0.016
        case .viola, .cello, .flute, .reed, .brush: atkCoef = 0.00055
        default: atkCoef = 0.009
        }
        let soft = activeMode == .sleep ? 0.5 : 1.0
        // Hands are never exact: vary touch and timing. Arpeggios stay machine-tight.
        let human = kind != .arp
        // Shape a four-bar gesture, easing into the next downbeat.
        let phrase = sin(.pi * Double(step % (4 * barSteps)) / Double(4 * barSteps))
        let amp = human ? amp * (0.85 + 0.20 * phrase) * (0.9 + 0.2 * composition.nextUnit()) : amp
        let pan = pan + 0.035 * sin(2 * .pi * lfoPhase)
        let delay = human ? delay + Int(composition.nextUnit() * 0.014 * sampleRate) : delay
        notes[v] = Note(kind: kind, freq: freq, phase: 0, env: 1, decay: exp(-1 / (tau * sampleRate)),
                        atk: 0, atkCoef: atkCoef * 48000 / sampleRate, amp: amp * entranceGain, pan: pan,
                        delay: delay, active: true)
        notes[v].strike = min(1.25, amp * 16) * soft
        notes[v].hammer = 1
        notes[v].hammerDecay = exp(-1 / (0.008 * sampleRate))
        let bank = banks[kind.rawValue]
        if let bank, bank.ready {
            let note = bank.note(frequency: freq, velocity: amp, sampleRate: sampleRate)
            notes[v].sample = note.slot
            notes[v].sampleStep = note.step
            if grain {
                let length = sampleRate * (0.36 + 0.48 * composition.nextUnit())
                let available = Double(bank.slots[note.slot].count) - length * note.step - 2
                notes[v].samplePos = max(0, available) * composition.nextUnit()
                if activeTrack == .lofi {
                    notes[v].samplePos = min(Double(bank.slots[note.slot].count - 2), length * note.step)
                    notes[v].sampleStep = -note.step
                }
                notes[v].grainStep = 1 / length
            }
            // The recording has its own attack and decay; the envelope only damps it gently.
            notes[v].decay = exp(-1 / (tau * 2 * sampleRate))
        }
        if kind == .nylon {
            let period = sampleRate / freq
            let length = max(2, min(stringStride, Int(period + 0.5)))
            // The feedback average uses the next tap, advancing the loop by half a sample.
            let fraction = max(0, period - Double(length) + 0.5)
            notes[v].allpass = (1 - fraction) / (1 + fraction)
            notes[v].stringLength = length
            let line = strings + v * stringStride
            // Pluck position changes the relative strength of the upper partials.
            let angle = Double.pi * (0.16 + 0.14 * composition.nextUnit())
            let second = 0.24 * cos(angle)
            let third = 0.07 * sin(3 * angle) * soft
            var noise = 0.0
            for i in 0..<length {
                let position = Double(i) / Double(length)
                noise += (rng.nextBipolar() - noise) * 0.18
                line[i] = sin(2 * .pi * position) * 0.70
                    + sin(4 * .pi * position) * second + sin(6 * .pi * position) * third
                    + noise * 0.40 * soft
            }
        }
    }

    private func startPad(_ freq: Double) {
        let v = (0..<Self.padCount).first(where: { !pads[$0].active })
            ?? (0..<Self.padCount).min(by: { pads[$0].env < pads[$1].env })!
        pads[v] = Pad(freq: freq, p1: composition.nextUnit(), p2: composition.nextUnit(), p3: composition.nextUnit(),
                      env: 0, target: 1, active: true)
    }

    // MARK: Helpers

    /// Semitone offset of a key `steps` fifths from home, folded into -5...6.
    private static func keyOffset(_ steps: Int) -> Int {
        let pc = ((steps * 7) % 12 + 12) % 12
        return pc > 6 ? pc - 12 : pc
    }

    /// Bars between key changes: a few minutes in Focus/Relax, much rarer in Meditate.
    private func modulationInterval() -> Int {
        let range = activeMode == .meditate ? 100...200 : 40...80
        return Int.random(in: range, using: &composition)
    }

    /// Bass note for a chord degree, kept above about A1 so drift never goes subsonic.
    private func bassHz(_ degree: Int) -> Double {
        var m = rootMidi - 12 + scale[degree]
        while m < 33 { m += 12 }
        return midiToHz(Double(m))
    }

    private func noteMidi(_ idx: Int) -> Int { rootMidi + scale[idx % 7] + 12 * (idx / 7) }

    @inline(__always) private func table(_ phase: Double) -> Double {
        let x = phase * Double(Self.tableSize)
        let i = Int(x), f = Float(x - Double(i))
        return Double(warmTable[i] + (warmTable[i + 1] - warmTable[i]) * f)
    }
}

// MARK: - DSP building blocks

/// A two-bar melodic idea, held in fixed-size vectors so the audio thread never allocates.
private struct Motif {
    var count = 3
    var steps = SIMD8<Int8>(0, 6, 16, 0, 0, 0, 0, 0)     // sixteenths from the start
    var offsets = SIMD8<Int8>(0, 2, 1, 0, 0, 0, 0, 0)    // indexes into the melody notes
    var endings = SIMD8<Int8>(0, 1, 0, 0, 0, 0, 0, 0)    // replace the last two in the answer

    private static func gap(_ i: Int) -> Int { i == 0 ? 2 : (i < 3 ? 4 : (i == 3 ? 6 : 8)) }
    private static func move(_ i: Int) -> Int { i == 0 ? -2 : (i < 3 ? -1 : (i < 5 ? 1 : i - 3)) }

    init() {}

    init(using rng: inout XorShift) {
        count = Int.random(in: 3...5, using: &rng)
        var step = 0, note = Int.random(in: 0...3, using: &rng)
        for n in 0..<count {
            steps[n] = Int8(step)
            offsets[n] = Int8(note)
            endings[n] = Int8(note)
            step += Self.gap(Int.random(in: 0..<5, using: &rng))
            // Mostly stepwise, with the odd leap.
            let move = Self.move(Int.random(in: 0..<7, using: &rng))
            note = note + move < 0 || note + move > 5 ? note - move : note + move
            note = min(5, max(0, note))
        }
        // The answer steps down to rest on a low chord tone.
        endings[count - 2] = 1
        endings[count - 1] = 0
    }
}

struct Pad {
    var freq = 0.0, p1 = 0.0, p2 = 0.0, p3 = 0.0, env = 0.0, target = 0.0
    var active = false
}

struct Note {
    var grainPhase = 0.0, grainStep = 0.0
    var kind: Instrument = .bell
    var freq = 0.0, phase = 0.0, env = 0.0, decay = 0.0, atk = 0.0, atkCoef = 0.0, amp = 0.0, pan = 0.5
    var partial = 0.0, strike = 0.0, hammer = 0.0, hammerDecay = 0.0
    var stringIndex = 0, stringLength = 0
    var allpass = 0.0, previousInput = 0.0, previousOutput = 0.0
    var body = 0.0, bodyVelocity = 0.0
    var sample = -1                      // recording in use, or -1 for synthesis
    var samplePos = 0.0, sampleStep = 0.0
    var delay = 0
    var active = false
}

/// Three-way Linkwitz-Riley (24 dB/octave) crossover. `all` is the three bands summed (flat
/// magnitude, shifted phase) and `mid` is the middle band, in phase with it.
struct BandSplit {
    /// Two identical Butterworth sections in series.
    private struct Slope {
        var first: Biquad, second: Biquad
        init(_ cutoff: Double, _ sampleRate: Double, highPass: Bool) {
            first = Biquad(cutoff: cutoff, sampleRate: sampleRate, highPass: highPass)
            second = first
        }
        @inline(__always) mutating func process(_ x: Double) -> Double { second.process(first.process(x)) }
    }

    private var below: Slope, above: Slope      // split at the low edge
    private var midPass: Slope, topPass: Slope  // split at the high edge
    private var belowLow: Slope, belowHigh: Slope  // gives the bottom band the same phase shift

    init(low: Double, high: Double, sampleRate: Double) {
        below = Slope(low, sampleRate, highPass: false)
        above = Slope(low, sampleRate, highPass: true)
        midPass = Slope(high, sampleRate, highPass: false)
        topPass = Slope(high, sampleRate, highPass: true)
        belowLow = midPass
        belowHigh = topPass
    }

    @inline(__always) mutating func process(_ x: Double) -> (all: Double, mid: Double) {
        let bottom = below.process(x), rest = above.process(x)
        let mid = midPass.process(rest)
        let all = belowLow.process(bottom) + belowHigh.process(bottom) + mid + topPass.process(rest)
        return (all, mid)
    }
}

struct Biquad {
    private let b0, b1, b2, a1, a2: Double
    private var z1 = 0.0, z2 = 0.0

    init(cutoff: Double, sampleRate: Double, highPass: Bool) {
        let w = 2 * .pi * cutoff / sampleRate
        let c = cos(w), alpha = sin(w) / 2.0.squareRoot()
        let a0 = 1 + alpha
        b0 = (highPass ? 1 + c : 1 - c) / 2 / a0
        b1 = (highPass ? -(1 + c) : 1 - c) / a0
        b2 = b0
        a1 = -2 * c / a0
        a2 = (1 - alpha) / a0
    }

    @inline(__always) mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// Paul Kellet's economy pink-noise filter.
struct Pink {
    var b0 = 0.0, b1 = 0.0, b2 = 0.0
    mutating func next(_ w: Double) -> Double {
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        return b0 + b1 + b2 + w * 0.1848
    }
}

/// Fractional delay line with linear interpolation.
final class DelayLine {
    private let buf: UnsafeMutablePointer<Float>
    private let size: Int
    private var pos = 0

    init(capacity: Int) {
        size = capacity
        buf = .allocate(capacity: capacity)
        buf.initialize(repeating: 0, count: capacity)
    }
    deinit { buf.deallocate() }

    @inline(__always) func read(_ delay: Double) -> Double {
        let d = min(Double(size - 2), max(1, delay))
        var r = Double(pos) - d
        if r < 0 { r += Double(size) }
        let i = Int(r), f = Float(r - Double(i))
        let j = i + 1 == size ? 0 : i + 1
        return Double(buf[i] + (buf[j] - buf[i]) * f)
    }

    @inline(__always) func write(_ x: Float) {
        buf[pos] = x
        pos += 1; if pos == size { pos = 0 }
    }
}

/// Small, allocation-free PRNG for the audio thread.
struct XorShift: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
    mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func nextBipolar() -> Double { nextUnit() * 2 - 1 }
}

private func sortAscending(_ p: UnsafeMutablePointer<Double>, _ n: Int) {
    guard n > 1 else { return }
    for i in 1..<n {
        let x = p[i]; var j = i - 1
        while j >= 0 && p[j] > x { p[j + 1] = p[j]; j -= 1 }
        p[j + 1] = x
    }
}

@inline(__always) private func wrap(_ x: Double) -> Double { x >= 1 ? x - 1 : x }
@inline(__always) private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
@inline(__always) private func midiToHz(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }
