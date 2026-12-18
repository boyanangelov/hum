# Hum

A macOS menu-bar app that generates endless focus, relax and sleep music in real time. It modulates the music at brainwave-band rates, an idea inspired by Brain.fm's research, and composes as it plays. Hum combines bundled instrument and field recordings with live synthesis. No streaming, no account.

Version 1 menu demo (the menus changed in 2.0)

![Switching modes, tracks and nature sounds from the menu bar](docs/menu-demo.gif)

([MP4 version with sound](docs/menu-demo.mp4). The soundtrack was rendered by Hum's engine replaying the same clicks, not captured live.)

## Why

Apps like Brain.fm make music for focus and sleep using *amplitude modulation*: the volume pulses quickly and steadily, which is meant to nudge brain activity toward a target rhythm. Brain.fm's peer-reviewed study (Woods et al., *Communications Biology*, 2024) found that music with ~16 Hz modulation helped some people sustain attention, especially people with ADHD symptoms.

Hum is a free, open, offline take on that idea:

- **It keeps evolving.** A generative composer writes the music as it plays, bringing back short musical ideas as chords, drums and textures change.
- **It runs locally.** No subscription, no streaming, no network access.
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

**Modes** set the modulation rate, starting key and tempo. Variations can change the scale, key and tempo.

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
| Berlin | Analog sequences and four-on-the-floor kick |
| Jazz Room | Walking bass, swing, brushes and clarinet |
| Neoclassical | Piano and strings in 3/4 |
| Tape | Warped keys, crackle and half-time beat |
| Tokyo | Pentatonic harp and flute |
| Space | Overlapping grains of recorded organ and long pads |
| Organic | Marimba, bongo and shaker in 6/8 |
| Dub | Offbeat chords, deep bass and ping-pong echo |
| Library | Cello, harp and clarinet |
| Glitch | Short electronic notes and cut-up shaker rhythms |
| Nordic | Sparse piano over sustained strings |
| Bossa | Syncopated guitar, bass and shaker |

**Variations.** The second menu offers six arrangements per track. Try Lo-fi → Sunday for upright piano with brushes, Balcony for plucked strings, or Daydream for reversed electric piano fragments. Shuffle chooses a different variation and seed. During long sessions, a second instrument takes over selected phrases in a 24–36 minute cycle.

**Auto** (formerly Explore) changes to a related track and a new mix of sound layers every 5–8 minutes while playing. It avoids the last three tracks and dips the music for transitions. It stops changing tracks during the last fifth of a timed session.

**Favourites** saves the mode, track, seed, three sound layers, mix and modulation locally. Recalling a favourite turns Auto off and keeps your current master volume and timer. It recalls the musical arrangement, not the playback position or the exact point in a field recording.

**Sound layers.** Choose up to three scenes and set each level independently. Select Off to remove a layer. New synthesized scenes include Rain on a Tent, Car Roof, Rolling Thunder, Mountain Cabin, Bamboo Forest, Jungle Dawn, Underwater, Airplane Cabin, Spaceship, Quiet Library, City at Night, Sailing Boat, Snowstorm, Summer Meadow, Japanese Garden and Cathedral.

**Nature scenes** play underneath the music and are never modulated: Rain, Rainy Street (rain and passing cars in a city evening), Ocean Surf, Seaside (lapping waves and gulls), Stream, Forest (birdsong), Wind, Fireplace, Night (crickets), Train (recorded inside a carriage), Thunderstorm, Café, and the synthesized Rain on Glass and Cabin Fan.

**Controls:** volume; separate music, nature and noise levels; modulation strength; a session timer (25, 50, 90 or 120 minutes, ending with a gentle fade); and Launch at login. Press Space to play or pause while the menu is open.

**Timed sessions** follow the same proportions at every duration. In a 50-minute Focus session, the music opens gently for five minutes, brings in the beat over the next ten, holds a steady groove until minute 40 and winds down to the home chord from minute 47. Relax and Meditate gradually thin out. Sleep loses percussion by 40% of the session and foreground notes by 80%, leaving a darker sustained background. The timer ends with an eight-second fade (30 seconds in Sleep). Cancel the timer to return to endless playback.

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
# mode 0-3, track 0-20, nature 0-30, seconds, output file (env: VOL MUSIC NATURE NOISE INTENSITY SEED)
.build/hum-render 0 1 2 60 lofi-rainy-street.wav
# Preview a two-minute Focus session including the fade
SESSION=120 SEED=123 .build/hum-render 0 1 0 130 session.wav
# SEED modulo 6 selects the variation. Two optional extra scene IDs and levels
SEED=125 SCENE2=17 LEVEL2=0.4 SCENE3=8 LEVEL3=0.5 .build/hum-render 0 1 15 30 layered.wav
# Check session curves, arrangement transitions and transport
swiftc -O Sources/HumCore/*.swift Tests/main.swift -o .build/session-check
.build/session-check
```

The bottom of the Hum menu shows the release version and a UTC build timestamp in `YYMMDD.HHMMSS` format. Match it against the build command’s output to identify the running build. Bump `VERSION` in `build.sh` for each release.

## Start at login

Tick **Launch at login** in the menu. Hum registers itself as a login item through macOS (`SMAppService`), and it appears under **System Settings ▸ General ▸ Login Items**. Untick it to remove it. Install the app in Applications first, so the login item points at a copy that stays put.

## How it works

`Sources/HumCore/Synth.swift` is a sample-level synthesizer running inside an `AVAudioSourceNode`. It doesn't allocate memory on the audio thread.

- **Composition:** a 16th-note sequencer groups steps into 4/4, 3/4 or 6/8 and drives two to four full passages before a quieter passage and a gradual return, eight-bar melodic phrases with a statement and an answer, lighter passages and returns to the home chord. On melodic tracks, the opening idea can return with a changed ending after nine minutes, adapted to the current chord. Note timing and touch vary within a four-bar dynamic curve. Chord voicings keep shared pad tones ringing and limit jumps between notes.
- **Instruments:** detuned wavetable pads, a sampled electric piano (with a synthesized FM fallback), a sampled grand piano (with a synthesized felt piano as fallback), a modeled nylon-string pluck with varying finger position, sine bells, arpeggios and a sub or plucked bass.
- **Drums:** synthesized kick, snare and hats, with swing on the Lo-fi track, occasional ghost notes and breakdowns.
- **Effects:** ping-pong echo, a stereo feedback-delay-network reverb, gentle music saturation and a look-ahead limiter on the output.
- **Modulation:** a raised-cosine dip in volume near the mode's rate, applied after the reverb (so the reverb doesn't smear it) to the 200 Hz–1 kHz band of the music only. The rate is rounded to a whole number of pulses per beat and realigned at each bar, so the table's rates are approximate. Both ideas follow Woods et al. (2024); the implementation is Hum's own and untested.
- **Nature:** `Sources/HumCore/Nature.swift` builds each scene from filtered noise plus short sound events: raindrops, bubbles, crackles, birdsong, gulls, crickets, passing cars and rail clacks.
- **Real recordings:** the original twelve scenes play looped field recordings (`Assets/nature_N.m4a`, about 4 minutes each, cross-faded so the loop doesn't click). They are decoded the first time you pick a scene, and only the selected recordings stay in memory. The synthesized versions in `Nature.swift` remain as a fallback if a file is missing. Café has no synthesized version.

## Credits

The upright piano, organ, cello and viola sections, plucked contrabass, flute, clarinet, harp, marimba, shaker and bongo use [VS Chamber Orchestra Community Edition](https://github.com/sgossner/VSCO-2-CE) ([CC0](https://github.com/sgossner/VSCO-2-CE/blob/master/LICENSE)). Recorded by Sam Gossner and Simon Dalzell, with sample cutting by Elan Hickler/Soundemote. Hum uses trimmed, level-adjusted mono excerpts at 32 kHz. Guitar, felt piano, Wurlitzer-style keys, kalimba, vibraphone and brushes are synthesized.

The nature loops use CC0 (public domain) field recordings on [Freesound](https://freesound.org). They were trimmed, loudness-matched, lightly compressed, cross-faded into loops and resampled to 32 kHz.

| Scene | Recording | By |
|---|---|---|
| Rain | [20260531 Raining in Bangkok 01](https://freesound.org/s/856405/) | kijjaz |
| Rainy Street | [Raining In the City Ambience](https://freesound.org/s/607228/) | RyanKingArt |
| Ocean Surf | [Ocean_coast_04_092025_0659AM](https://freesound.org/s/827530/) | YevgVerh |
| Seaside | [Seaside soft waves](https://freesound.org/s/466649/) | anraana |
| Stream | [Water stream](https://freesound.org/s/550756/) | chrov_ |
| Forest | [Forest Birds 01](https://freesound.org/s/465170/) | Pivou |
| Wind | [mega wind 01](https://freesound.org/s/182123/) | Julien Nicolas |
| Fireplace | [Aachen_Burning Fireplace Crackling Fire Sounds](https://freesound.org/s/501417/) | visionear |
| Night | [Crickets At Night - Raw sound](https://freesound.org/s/522299/) | Defelozedd94 |
| Train | [inside a train](https://freesound.org/s/143205/) | bisanu6 |
| Thunderstorm | [Thunderstorm Ambience 2](https://freesound.org/s/157002/) | chrscrwfrd18 |
| Café | [MS STEREO Coffee Shop, 6 People, low chatter, refrigerator, barista movement](https://freesound.org/s/403065/) and [140812_Vienna_CafeZentral_R](https://freesound.org/s/252704/) | AwenAudio, blaukreuz |

The Rainy Street and Train loops were made from Freesound's preview files. The older demos use earlier recordings: the Meditate demo uses [train_ride_inside](https://freesound.org/s/237600/) by fbtz (CC0).

The piano notes are from the [Salamander Grand Piano V3](https://github.com/sfzinstruments/SalamanderGrandPiano) by Alexander Holm, licensed under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Changes: a subset of notes and velocity layers, trimmed to under 7 seconds, faded out, level-adjusted, resampled to 32 kHz and encoded as AAC.

The electric piano notes are based on [jRhodes3d](https://github.com/sfzinstruments/jlearman.jRhodes3d) by Jeffrey Learman, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Changes: two velocity layers of the stereo version, trimmed to under 6 seconds, faded out, level-adjusted, resampled to 32 kHz and encoded as AAC.

## License

[MIT](LICENSE)
