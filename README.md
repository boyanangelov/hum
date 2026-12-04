# Hum

A macOS menu-bar app that generates endless focus, relax and sleep music in real time. It modulates the music at brainwave-band rates, an idea inspired by Brain.fm's research, and composes as it plays. The nature scenes, piano and electric piano use bundled recordings; everything else is synthesized live. No streaming, no account.

![Switching modes, tracks and nature sounds from the menu bar](docs/menu-demo.gif)

([MP4 version with sound](docs/menu-demo.mp4). The soundtrack was rendered by Hum's engine replaying the same clicks, not captured live.)

## Why

Apps like Brain.fm make music for focus and sleep using *amplitude modulation*: the volume pulses quickly and steadily, which is meant to nudge brain activity toward a target rhythm. Brain.fm's peer-reviewed study (Woods et al., *Communications Biology*, 2024) found that music with ~16 Hz modulation helped some people sustain attention, especially people with ADHD symptoms.

Hum is a free, open, offline take on that idea:

- **It keeps evolving.** A generative composer writes the music as it plays, bringing back short musical ideas as chords, drums and textures change.
- **It runs locally.** No subscription, no streaming, no network access. It uses about 2–9% of one CPU core.
- **It's tunable.** You choose how strong the modulation is, from none at all to deep.

A caveat: only the 16 Hz Focus setting is close to what has been studied. The Relax, Meditate and Sleep rates extend the same idea to other brainwave bands, and Hum's own sounds have not been tested in any study. Treat it as pleasant background music, not a medical tool.

## Listen

Each clip is 30 seconds, rendered by Hum's engine:

- [Focus · Lo-fi · Rainy Street](docs/audio/focus-lofi-rainy-street.m4a)
- [Focus · Pulse](docs/audio/focus-pulse.m4a)
- [Relax · Piano · Seaside](docs/audio/relax-piano-seaside.m4a)
- [Meditate · Ambient · Old Train](docs/audio/meditate-ambient-old-train.m4a)
- [Sleep · Drone · Fireplace](docs/audio/sleep-drone-fireplace.m4a)

## What's inside

**Modes** set the modulation rate, key and tempo:

| Mode     | Modulation      | Music                                   |
|----------|-----------------|-----------------------------------------|
| Focus    | 16 Hz (beta)    | D dorian, brighter, more notes          |
| Relax    | 10 Hz (alpha)   | F lydian, slower                        |
| Meditate | 6 Hz (theta)    | C mixolydian, spacious                  |
| Sleep    | 2 Hz (delta)    | A aeolian, dark                         |

**Tracks** set the style:

| Track   | Sound                                                                          |
|---------|--------------------------------------------------------------------------------|
| Ambient | Warm detuned pads, glassy bell melodies                                        |
| Lo-fi   | Rhodes-style electric piano, swung hip-hop drums, plucked bass, vinyl crackle, tape warble |
| Piano   | Sparse broken-chord grand piano over a pad                                     |
| Pulse   | 16th-note arpeggios, four-on-the-floor kick, pads ducking on each kick         |
| Drone   | Slow, deep and beatless                                                        |
| Dream   | Tape-warped electric piano with distant bells                                   |
| Chill   | Grand piano over soft swung beats                                               |
| Downtempo | Syncopated drums, plucked bass and sparse electric piano                      |
| Acoustic | Fingerpicked nylon-string synth with a soft backing                             |

**Nature scenes** play underneath the music and are never modulated: Rain, Rainy Street (cars hissing past with a Doppler shift), Ocean Surf, Seaside (lapping waves and gulls), Stream, Forest (birdsong), Wind, Fireplace, Night (crickets) Old Train (a moving steam train recorded inside an empty carriage), Thunderstorm, Café, and the synthesized Rain on Glass and Cabin Fan.

**Controls:** volume; separate music, nature and noise levels; modulation strength; a session timer (25, 50, 90 or 120 minutes, ending with a gentle fade); and Launch at login. Press Space to play or pause while the menu is open.

## Download

Grab `Hum.zip` from the [latest release](https://github.com/boyanangelov/hum/releases/latest), unzip it and move `Hum.app` to Applications.

The app isn't signed with an Apple Developer ID, so macOS blocks it the first time. To open it anyway, right-click the app and choose **Open**, or go to **System Settings ▸ Privacy & Security** and click **Open Anyway**. You can also clear the quarantine flag from a terminal:

```sh
xattr -dr com.apple.quarantine /Applications/Hum.app
```

## Requirements

- A Mac running macOS 13 (Ventura) or later. The app is universal: Apple Silicon and Intel.
- To build from source: the Xcode Command Line Tools (`xcode-select --install`). Xcode itself isn't needed.

## Build & run

```sh
./build.sh
open build/Hum.app
```

Or build, install to `/Applications` and launch in one go:

```sh
./install.sh
```

To render audio offline (for example, to audition changes to the synth):

```sh
swiftc -O Sources/HumCore/*.swift Sources/HumRender/main.swift -o .build/hum-render
# mode 0-3, track 0-8, nature 0-14, seconds, output file (env: VOL MUSIC NATURE NOISE INTENSITY SEED)
.build/hum-render 0 1 2 60 lofi-rainy-street.wav
```

The bottom of the Hum menu shows the release version and a UTC build timestamp in `YYMMDD.HHMMSS` format. Match it against the build command’s output to identify the running build. Bump `VERSION` in `build.sh` for each release.

## Start at login

Tick **Launch at login** in the menu. Hum registers itself as a login item through macOS (`SMAppService`), and it appears under **System Settings ▸ General ▸ Login Items**. Untick it to remove it. Install the app in Applications first, so the login item points at a copy that stays put.

## How it works

`Sources/HumCore/Synth.swift` is a sample-level synthesizer running inside an `AVAudioSourceNode`. It doesn't allocate memory on the audio thread.

- **Composition:** a 16th-note sequencer drives sections arranged in a four-part arc (two full, one with softer drums, one that builds back), eight-bar melodic phrases with a statement and an answer, lighter passages and returns to the home chord. Note timing and touch vary slightly. Chord voicings keep shared pad tones ringing and limit jumps between notes.
- **Instruments:** detuned wavetable pads, a sampled electric piano (with a synthesized FM fallback), a sampled grand piano (with a synthesized felt piano as fallback), a modeled nylon-string pluck, sine bells, arpeggios and a sub or plucked bass.
- **Drums:** synthesized kick, snare and hats, with swing on the Lo-fi track, occasional ghost notes and breakdowns.
- **Effects:** ping-pong echo, a stereo feedback-delay-network reverb and a look-ahead limiter on the output.
- **Modulation:** a raised-cosine dip in volume near the mode's rate, applied after the reverb (so the reverb doesn't smear it) to the 200 Hz–1 kHz band of the music only. The rate is rounded to a whole number of pulses per beat and realigned at each bar, so the table's rates are approximate. Both ideas follow Woods et al. (2024); the implementation is Hum's own and untested.
- **Nature:** `Sources/HumCore/Nature.swift` builds each scene from filtered noise plus short sound events: raindrops, bubbles, crackles, birdsong, gulls, crickets, passing cars and rail clacks.
- **Real recordings:** the original twelve scenes play looped field recordings (`Assets/nature_N.m4a`, about 4 minutes each, cross-faded so the loop doesn't click). They are decoded the first time you pick a scene, and only the selected one stays in memory. The synthesized versions in `Nature.swift` remain as a fallback if a file is missing. Café has no synthesized version.

## Credits

The nature loops use CC0 (public domain) field recordings on [Freesound](https://freesound.org), except Old Train, which is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). They were trimmed, loudness-matched, lightly compressed, cross-faded into loops and resampled to 32 kHz.

| Scene | Recording | By |
|---|---|---|
| Rain | [20260531 Raining in Bangkok 01](https://freesound.org/s/856405/) | kijjaz |
| Rainy Street | [Semi-quiet street in city, cars passing by, light rain](https://freesound.org/s/258165/) | Pfannkuchn |
| Ocean Surf | [Ocean_coast_04_092025_0659AM](https://freesound.org/s/827530/) | YevgVerh |
| Seaside | [Seaside soft waves](https://freesound.org/s/466649/) | anraana |
| Stream | [Water stream](https://freesound.org/s/550756/) | chrov_ |
| Forest | [Forest Birds 01](https://freesound.org/s/465170/) | Pivou |
| Wind | [mega wind 01](https://freesound.org/s/182123/) | Julien Nicolas |
| Fireplace | [Aachen_Burning Fireplace Crackling Fire Sounds](https://freesound.org/s/501417/) | visionear |
| Night | [Crickets At Night - Raw sound](https://freesound.org/s/522299/) | Defelozedd94 |
| Old Train | [Interior Carriage Slow Moving Steam Train](https://freesound.org/people/kangaroovindaloo/sounds/442209/) | kangaroovindaloo (CC BY 4.0) |
| Thunderstorm | [Thunderstorm Ambience 2](https://freesound.org/s/157002/) | chrscrwfrd18 |
| Café | [MS STEREO Coffee Shop, 6 People, low chatter, refrigerator, barista movement](https://freesound.org/s/403065/) and [140812_Vienna_CafeZentral_R](https://freesound.org/s/252704/) | AwenAudio, blaukreuz |

The bundled Old Train loop uses the stereo preview, trimmed, filtered, level-adjusted, cross-faded and re-encoded. The older Meditate demo uses [train_ride_inside](https://freesound.org/s/237600/) by fbtz (CC0).

The piano notes are from the [Salamander Grand Piano V3](https://github.com/sfzinstruments/SalamanderGrandPiano) by Alexander Holm, licensed under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Changes: a subset of notes and velocity layers, trimmed to under 7 seconds, faded out, level-adjusted, resampled to 32 kHz and encoded as AAC.

The electric piano notes are based on [jRhodes3d](https://github.com/sfzinstruments/jlearman.jRhodes3d) by Jeffrey Learman, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Changes: two velocity layers of the stereo version, trimmed to under 6 seconds, faded out, level-adjusted, resampled to 32 kHz and encoded as AAC.

## License

[MIT](LICENSE)
