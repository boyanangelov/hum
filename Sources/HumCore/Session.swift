/// Musical targets for the current fraction of a timed session. Negative means untimed.
struct SessionShape {
    var rhythm = 1.0
    var notes = 1.0
    var brightness = 1.0
    var resolving = false

    init(mode: Mode, progress p: Double) {
        guard p >= 0 else { return }
        func rise(_ start: Double, _ end: Double) -> Double {
            let x = min(1, max(0, (p - start) / (end - start)))
            return x * x * (3 - 2 * x)
        }
        resolving = p >= 0.94
        switch mode {
        case .focus:
            rhythm = rise(0.10, 0.30) * (1 - rise(0.80, 0.94))
            notes = (0.55 + 0.45 * rise(0, 0.22)) * (1 - rise(0.80, 0.99))
            brightness = 0.72 + 0.28 * notes
        case .relax, .meditate:
            let settle = rise(0.25, 0.95)
            rhythm = (mode == .relax ? 1 : 0.65) * (1 - settle)
            notes = (1 - 0.45 * settle) * (1 - rise(0.84, 0.99))
            brightness = 1 - 0.4 * settle
        case .sleep:
            rhythm = 1 - rise(0, 0.40)
            notes = 1 - rise(0.15, 0.80)
            brightness = 1 - 0.75 * rise(0, 0.9)
        }
    }
}

/// Choose transitions only on phrase boundaries. A quiet passage always leads back
/// through a build, and the full arrangement lasts between two and four phrases.
struct Arrangement {
    enum Part { case full, breath, build }
    private(set) var part = Part.full
    private var fullPhrases = 0

    mutating func advance(using rng: inout XorShift) {
        switch part {
        case .full:
            fullPhrases += 1
            if fullPhrases >= 4 || (fullPhrases >= 2 && rng.nextUnit() < 0.48) {
                part = .breath
            }
        case .breath: part = .build
        case .build:
            part = .full
            fullPhrases = 0
        }
    }
}
