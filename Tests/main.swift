// swiftc -O Sources/HumCore/*.swift Tests/main.swift -o .build/session-check && .build/session-check
import Foundation

for mode in Mode.allCases {
    let endless = SessionShape(mode: mode, progress: -1)
    precondition(endless.rhythm == 1 && endless.notes == 1 && !endless.resolving)
    var previous = endless
    for i in 0...1000 {
        let shape = SessionShape(mode: mode, progress: Double(i) / 1000)
        precondition((0...1).contains(shape.notes) && (0...1).contains(shape.rhythm))
        precondition(shape.resolving == (i >= 940))
        if mode == .sleep {
            precondition(shape.rhythm <= previous.rhythm && shape.notes <= previous.notes)
            precondition(shape.brightness <= previous.brightness)
        }
        previous = shape
    }
    precondition(previous.rhythm == 0 && previous.notes == 0)
}
for (minute, rhythm) in [(0, 0.0), (5, 0), (10, 0.5), (15, 1), (40, 1), (47, 0)] {
    let focus = SessionShape(mode: .focus, progress: Double(minute) / 50)
    precondition(abs(focus.rhythm - rhythm) < 0.0001)
}

var rng = XorShift(seed: 123)
var arrangement = Arrangement()
var lengths = Set<Int>()
var full = 0
for _ in 0..<500 {
    let before = arrangement.part
    arrangement.advance(using: &rng)
    switch before {
    case .full:
        full += 1
        if arrangement.part == .breath {
            lengths.insert(full)
            full = 0
        }
    case .breath: precondition(arrangement.part == .build)
    case .build: precondition(arrangement.part == .full)
    }
}
precondition(lengths == [2, 3, 4])

// Exercise cancellation, restarting, mode and track changes, and fading to silence.
let synth = Synth(sampleRate: 48000, seed: 1)
var left = [Float](repeating: 0, count: 512)
var right = left
synth.isPlaying = true
synth.fadeSeconds = 0.1
for mode in Mode.allCases {
    synth.mode = mode
    for track in Track.allCases {
        synth.track = track
        for progress in [0.0, 0.5, 0.98, -1.0] {
            synth.sessionProgress = progress
            for _ in 0..<40 {
                synth.render(frames: 512, left: &left, right: &right)
                precondition(left.allSatisfy { abs($0) <= 1 } && right.allSatisfy { abs($0) <= 1 })
            }
        }
    }
}
synth.isPlaying = false
for _ in 0..<40 { synth.render(frames: 512, left: &left, right: &right) }
precondition(!synth.isAudible && left.allSatisfy { $0 == 0 } && right.allSatisfy { $0 == 0 })
print("Session checks passed")

precondition(Track.allCases.count == 21 && NatureSound.allCases.count == 31)
precondition(Track.colours.count == Track.allCases.count)
precondition(Track.routes.count == Track.allCases.count - Track.berlin.rawValue)
for track in Track.allCases {
    precondition(Set(Track.colours[track.rawValue]).count == 6)
    precondition(track.neighbours.contains { $0 != track })
}
for (_, bank) in SampledInstrument.library {
    for midi in bank.roots {
        for layer in 0..<bank.layers {
            let url = URL(fileURLWithPath: "Assets/\(bank.name(midi: midi, layer: layer)).m4a")
            guard let sample = SceneSample.load(url: url) else { fatalError(url.path) }
            synth.setSample(bank, midi: midi, layer: layer, sample)
        }
    }
}
synth.isPlaying = true
synth.mode = .focus
synth.ambience = 0
synth.volume = 0.7
for track in Track.allCases {
    synth.track = track
    var levels: [Int] = []
    for variation in 0..<6 {
        synth.arrangementSeed = UInt64(120 + variation)
        var energy = 0.0
        for block in 0..<900 {
            synth.render(frames: 512, left: &left, right: &right)
            if block > 300 {
                for sample in left { energy += Double(sample * sample) }
            }
        }
        precondition(energy.isFinite && energy > 0.01)
        levels.append(Int(10 * log10(energy / (599 * 512))))
    }
    print(track.title, levels)
}
synth.musicLevel = 0
synth.natureLevel = 1
for scene in NatureSound.allCases where scene.rawValue >= 15 {
    synth.nature = scene
    var energy = 0.0
    for block in 0..<400 {
        synth.render(frames: 512, left: &left, right: &right)
        if block > 300 { for sample in left { energy += Double(sample * sample) } }
    }
    precondition(energy.isFinite && energy > 0.001, scene.title)
}
synth.nature = .none
synth.secondScene = .garden
synth.thirdScene = .plane
for _ in 0..<400 { synth.render(frames: 512, left: &left, right: &right) }
precondition(left.contains { abs($0) > 0.001 })
print("All 126 variations, new scenes and layered playback passed")
