import AVFoundation
import Combine
import ServiceManagement

struct Favourite: Codable, Identifiable {
    let id: UUID
    let seed: UInt64
    let mode, track, first, second, third: Int
    let music, level1, level2, level3, noise, modulation: Double

    var title: String {
        guard let style = Track(rawValue: track), let mode = Mode(rawValue: mode) else { return "Unknown" }
        return "\(mode.title) · \(style.title) · \(style.variationName(Int(seed % 6))) · \(seed % 10000)"
    }
}

@MainActor
final class Player: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published var mode: Mode { didSet { synth.mode = mode; save() } }
    @Published var track: Track { didSet { synth.track = track; save() } }
    @Published var nature: NatureSound { didSet { synth.nature = nature; loadSample(nature); save() } }
    @Published var second: NatureSound { didSet { synth.secondScene = second; loadSample(second, layer: 1); save() } }
    @Published var third: NatureSound { didSet { synth.thirdScene = third; loadSample(third, layer: 2); save() } }
    @Published var level2: Double { didSet { synth.secondLevel = level2; save() } }
    @Published var level3: Double { didSet { synth.thirdLevel = level3; save() } }
    @Published private(set) var seed: UInt64 { didSet { synth.arrangementSeed = seed } }
    @Published private(set) var favourites: [Favourite] = []
    @Published var exploring = false { didSet { scheduleExplore() } }
    private var exploreWork: DispatchWorkItem?
    private var recent: [Track] = []
    private var lastPlayedSeed: UInt64?
    @Published var volume: Double { didSet { synth.volume = volume; save() } }
    @Published var musicLevel: Double { didSet { synth.musicLevel = musicLevel; save() } }
    @Published var natureLevel: Double { didSet { synth.natureLevel = natureLevel; save() } }
    @Published var intensity: Double { didSet { synth.intensity = intensity; save() } }
    @Published var ambience: Double { didSet { synth.ambience = ambience; save() } }
    @Published private(set) var timerEnd: Date?
    @Published private(set) var now = Date()
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            do {
                if launchAtLogin { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Hum: launch-at-login change failed: \(error)")
            }
        }
    }

    private let engine = AVAudioEngine()
    private let synth: Synth
    private var timerDuration = 0.0
    private var ticker: Timer?
    private var stopWork: DispatchWorkItem?
    private let defaults: UserDefaults

    init(defaults d: UserDefaults = .standard) {
        defaults = d
        mode = Mode(rawValue: d.integer(forKey: "mode")) ?? .focus
        track = Track(rawValue: d.integer(forKey: "track")) ?? .ambient
        nature = NatureSound(rawValue: d.integer(forKey: "nature")) ?? .none
        second = NatureSound(rawValue: d.integer(forKey: "second")) ?? .none
        third = NatureSound(rawValue: d.integer(forKey: "third")) ?? .none
        level2 = d.object(forKey: "level2") as? Double ?? 0.5
        level3 = d.object(forKey: "level3") as? Double ?? 0.5
        let initialSeed = UInt64.random(in: 1...UInt64.max)
        seed = initialSeed
        if let data = d.data(forKey: "favourites") {
            favourites = (try? JSONDecoder().decode([Favourite].self, from: data)) ?? []
        }
        volume = d.object(forKey: "volume") as? Double ?? 0.7
        musicLevel = d.object(forKey: "musicLevel") as? Double ?? 1.0
        natureLevel = d.object(forKey: "natureLevel") as? Double ?? 0.7
        intensity = d.object(forKey: "intensity") as? Double ?? 0.7
        ambience = d.object(forKey: "ambience") as? Double ?? 0.1

        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sr = rate > 0 ? rate : 48000
        synth = Synth(sampleRate: sr, seed: initialSeed)
        synth.secondScene = second; synth.thirdScene = third
        synth.secondLevel = level2; synth.thirdLevel = level3
        synth.mode = mode
        synth.track = track
        synth.nature = nature
        synth.volume = volume
        synth.musicLevel = musicLevel
        synth.natureLevel = natureLevel
        synth.intensity = intensity
        synth.ambience = ambience
        loadSample(nature)
        loadSample(second, layer: 1)
        loadSample(third, layer: 2)
        loadInstruments()

        let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
        let s = synth
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, abl -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            s.render(frames: Int(frameCount), left: l, right: r)
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)

        // Restart after output device changes (headphones plugged in, etc.).
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying else { return }
                try? self.engine.start()
            }
        }

        // Self-tests for development: HUM_SELFTEST=audio (silent engine check) or =login.
        switch ProcessInfo.processInfo.environment["HUM_SELFTEST"] {
        case "audio":
            synth.volume = 0
            play()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
                print("SELFTEST audio engineRunning=\(engine.isRunning) rendering=\(synth.isAudible) sr=\(synth.sampleRate)")
                exit(synth.isAudible ? 0 : 1)
            }
        case "login":
            let service = SMAppService.mainApp
            do { try service.register() } catch { print("SELFTEST login register error: \(error)") }
            print("SELFTEST login after register: \(service.status.rawValue)")
            do { try service.unregister() } catch { print("SELFTEST login unregister error: \(error)") }
            print("SELFTEST login after unregister: \(service.status.rawValue)")
            exit(0)
        default:
            break
        }
    }

    // MARK: Nature recordings

    private var cleanup: DispatchWorkItem?
    private var sampleRequested = Array(repeating: Set<NatureSound>(), count: 3)

    /// Decode the bundled recording for a scene the first time it's needed, off the main thread.
    /// Only the selected scene stays in memory: the others are freed a few seconds after you move on.
    private func loadSample(_ scene: NatureSound, layer: Int = 0) {
        let synth = self.synth
        if let name = scene.sampleName, !sampleRequested[layer].contains(scene),
           let url = Bundle.main.url(forResource: name, withExtension: "m4a") {
            sampleRequested[layer].insert(scene)
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let sample = SceneSample.load(url: url) else { NSLog("Hum: could not load \(name).m4a"); return }
                DispatchQueue.main.async { [weak self] in
                    synth.setSceneSample(scene, sample, layer: layer)
                    self?.scheduleSampleCleanup()
                }
            }
        }
        scheduleSampleCleanup()
    }

    private func scheduleSampleCleanup() {
        cleanup?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            for (layer, current) in [self.nature, self.second, self.third].enumerated() {
                for scene in self.sampleRequested[layer] where scene != current && self.synth.hasSceneSample(scene, layer: layer) {
                    self.synth.releaseSceneSample(scene, layer: layer)
                    self.sampleRequested[layer].remove(scene)
                }
            }
        }
        cleanup = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    // MARK: Instrument recordings

    // All styles can draw from multiple banks. Decode once, away from the render thread.
    private func loadInstruments() {
        let synth = self.synth
        DispatchQueue.global(qos: .userInitiated).async {
            for (_, instrument) in SampledInstrument.library {
                for midi in instrument.roots {
                    for layer in 0..<instrument.layers {
                        let name = instrument.name(midi: midi, layer: layer)
                        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
                              let sample = SceneSample.load(url: url) else {
                            NSLog("Hum: missing sample \(name)")
                            continue
                        }
                        synth.setSample(instrument, midi: midi, layer: layer, sample)
                    }
                }
            }
        }
    }

    // MARK: Transport

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        stopWork?.cancel()
        if !isPlaying && !synth.isAudible && lastPlayedSeed == seed { shuffle() }
        lastPlayedSeed = seed
        synth.fadeSeconds = 2
        synth.isPlaying = true
        if !engine.isRunning {
            do { try engine.start() } catch { NSLog("Hum: engine start failed: \(error)"); return }
        }
        isPlaying = true
        scheduleExplore()
    }

    func pause(fade: Double = 1.5) {
        lastPlayedSeed = seed
        synth.fadeSeconds = fade
        synth.isPlaying = false
        isPlaying = false
        scheduleExplore()
        cancelTimer()
        // Stop the engine once the fade is done so we use no CPU while idle.
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isPlaying else { return }
            self.engine.stop()
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.5, execute: work)
    }

    // MARK: Arrangements

    var variation: Int { Int(seed % 6) }

    func choose(_ index: Int) {
        seed = UInt64.random(in: 1...((UInt64.max - 5) / 6)) * 6 + UInt64(index)
        scheduleExplore()
    }

    func shuffle() { choose((variation + Int.random(in: 1...5)) % 6) }

    /// Picks a fresh set of one to three different sound layers at gentle random levels.
    func shuffleLayers() {
        let pool = NatureSound.allCases.filter { $0 != .none }
        var picks = Array(pool.shuffled().prefix(Int.random(in: 1...3)))
        // Avoid landing on exactly the same first layer.
        if picks.first == nature, let swap = pool.filter({ $0 != nature }).randomElement() { picks[0] = swap }
        func level() -> Double { Double.random(in: 0.35...0.8) }
        nature = picks[0]; natureLevel = level()
        second = picks.count > 1 ? picks[1] : .none
        third = picks.count > 2 ? picks[2] : .none
        if picks.count > 1 { level2 = level() }
        if picks.count > 2 { level3 = level() }
    }

    func select(_ next: Track) {
        recent = Array((recent + [track]).suffix(3))
        track = next
        shuffle()
    }

    /// Moves to a related track with a new arrangement and a new mix of sound layers.
    private func advance() {
        let options = track.neighbours.filter { $0 != track && !recent.contains($0) }
        if let next = options.randomElement() { select(next) } else { shuffle() }
        shuffleLayers()
    }

    /// Skips ahead now, with the same dip as an automatic change, then restarts the Auto timer.
    func nextVariation() {
        exploreWork?.cancel()
        synth.transitionLevel = 0.25
        let change = DispatchWorkItem { [weak self] in self?.advance() }
        exploreWork = change
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: change)
    }

    private func scheduleExplore() {
        exploreWork?.cancel()
        synth.transitionLevel = 1
        guard exploring, isPlaying else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isPlaying, self.exploring else { return }
            if self.synth.sessionProgress >= 0.8 { self.scheduleExplore(); return }
            self.synth.transitionLevel = 0.25
            let change = DispatchWorkItem { [weak self] in
                guard let self, self.exploring, self.isPlaying else { return }
                self.advance()
            }
            self.exploreWork = change
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: change)
        }
        exploreWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Double.random(in: 300...480), execute: work)
    }

    func favourite() {
        let item = Favourite(id: UUID(), seed: seed, mode: mode.rawValue, track: track.rawValue,
                             first: nature.rawValue, second: second.rawValue, third: third.rawValue,
                             music: musicLevel, level1: natureLevel, level2: level2, level3: level3,
                             noise: ambience, modulation: intensity)
        favourites.insert(item, at: 0)
        saveFavourites()
    }

    func remove(_ item: Favourite) {
        favourites.removeAll { $0.id == item.id }
        saveFavourites()
    }

    private func saveFavourites() {
        defaults.set(try? JSONEncoder().encode(favourites), forKey: "favourites")
    }

    func recall(_ item: Favourite) {
        exploring = false
        mode = Mode(rawValue: item.mode) ?? .focus
        track = Track(rawValue: item.track) ?? .ambient
        lastPlayedSeed = nil
        seed = item.seed
        nature = NatureSound(rawValue: item.first) ?? .none
        second = NatureSound(rawValue: item.second) ?? .none
        third = NatureSound(rawValue: item.third) ?? .none
        musicLevel = item.music; natureLevel = item.level1
        level2 = item.level2; level3 = item.level3
        ambience = item.noise; intensity = item.modulation
    }

    // MARK: Timer

    func startTimer(minutes: Int) {
        now = Date()
        timerDuration = TimeInterval(minutes * 60)
        timerEnd = now.addingTimeInterval(timerDuration)
        synth.sessionProgress = 0
        if !isPlaying { play() }
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func cancelTimer() {
        ticker?.invalidate(); ticker = nil
        timerEnd = nil
        synth.sessionProgress = -1
    }

    private func tick() {
        now = Date()
        guard let end = timerEnd else { return }
        synth.sessionProgress = min(1, max(0, 1 - end.timeIntervalSince(now) / timerDuration))
        if now >= end {
            pause(fade: mode == .sleep ? 30 : 8)   // gentle fade-out
        }
    }

    var remainingText: String? {
        guard let end = timerEnd else { return nil }
        let s = max(0, Int(end.timeIntervalSince(now)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func save() {
        defaults.set(mode.rawValue, forKey: "mode")
        defaults.set(track.rawValue, forKey: "track")
        defaults.set(nature.rawValue, forKey: "nature")
        defaults.set(second.rawValue, forKey: "second")
        defaults.set(third.rawValue, forKey: "third")
        defaults.set(level2, forKey: "level2")
        defaults.set(level3, forKey: "level3")
        defaults.set(volume, forKey: "volume")
        defaults.set(musicLevel, forKey: "musicLevel")
        defaults.set(natureLevel, forKey: "natureLevel")
        defaults.set(intensity, forKey: "intensity")
        defaults.set(ambience, forKey: "ambience")
    }
}
