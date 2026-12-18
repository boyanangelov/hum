import SwiftUI

@main
struct HumApp: App {
    @StateObject private var player = Player()

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(player)
        } label: {
            Image(systemName: player.isPlaying ? player.mode.symbol : "waveform")
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuView: View {
    @EnvironmentObject var player: Player

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            section("Mode", detail: player.mode.band)
            HStack(spacing: 6) {
                ForEach(Mode.allCases) { m in
                    Chip(symbol: m.symbol, title: m.title, selected: player.mode == m) { player.mode = m }
                }
            }

            section("Track", detail: player.track.subtitle)
            HStack {
                Menu {
                    ForEach(Track.allCases) { t in
                        Button { player.select(t) } label: {
                            Label(t.title, systemImage: t == player.track ? "checkmark" : t.symbol)
                        }
                    }
                } label: { Label(player.track.title, systemImage: player.track.symbol) }
                Menu(player.track.variationName(player.variation)) {
                    ForEach(0..<6, id: \.self) { i in
                        Button(player.track.variationName(i)) { player.choose(i) }
                    }
                }
            }

            HStack {
                Button { player.shuffle() } label: { Label("Shuffle", systemImage: "shuffle") }
                    .help("New arrangement of this track")
                Toggle("Auto", isOn: $player.exploring)
                    .toggleStyle(.button)
                    .help("Every 5–8 minutes, move to a related track and a new mix of sound layers")
                Spacer()
                Menu {
                    Button("Save current mix") { player.favourite() }
                    if !player.favourites.isEmpty {
                        Divider()
                        ForEach(player.favourites) { f in
                            Button(f.title) { player.recall(f) }
                        }
                        Menu("Remove favourite") {
                            ForEach(player.favourites) { f in
                                Button(f.title) { player.remove(f) }
                            }
                        }
                    }
                } label: { Label("Favourites", systemImage: "star") }
                .fixedSize()
            }
            .controlSize(.small)

            HStack(alignment: .firstTextBaseline) {
                Text("SOUND LAYERS").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("Choose up to three").font(.caption2).foregroundStyle(.secondary)
                Button { player.shuffleLayers() } label: { Image(systemName: "shuffle") }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Shuffle the sound layers")
                    .accessibilityLabel("Shuffle sound layers")
            }
            .padding(.bottom, -6)
            VStack(spacing: 5) {
                layer(1, $player.nature, $player.natureLevel)
                layer(2, $player.second, $player.level2)
                layer(3, $player.third, $player.level3)
            }

            Divider()

            VStack(spacing: 6) {
                slider("Volume", "speaker.wave.2", $player.volume)
                slider("Music", "music.note", $player.musicLevel)
                slider("Noise", "wind", $player.ambience)
                slider("Modulation", "waveform.path.ecg", $player.intensity)
            }

            Divider()

            HStack {
                Image(systemName: "timer").foregroundStyle(.secondary).frame(width: 18)
                Text("Session").font(.callout)
                Spacer()
                Menu(player.timerEnd == nil ? "Off" : "Running") {
                    ForEach([25, 50, 90, 120], id: \.self) { m in
                        Button("\(m) minutes") { player.startTimer(minutes: m) }
                    }
                    if player.timerEnd != nil {
                        Divider()
                        Button("Cancel timer") { player.cancelTimer() }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack {
                Toggle("Launch at login", isOn: $player.launchAtLogin)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                Spacer()
                Text(versionLabel)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .help("Release version and UTC build timestamp")
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .font(.caption)
            }
        }
        .padding(16)
        .frame(width: 364)
    }

    private var versionLabel: String {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        guard let stamp = bundle.object(forInfoDictionaryKey: "HumBuildStamp") as? String else {
            return "v\(version)"
        }
        return "v\(version) (\(stamp))"
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.accentColor))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])

            VStack(alignment: .leading, spacing: 2) {
                Text("\(player.mode.title) · \(player.track.title)").font(.headline)
                Text(player.track.variationName(player.variation) + (player.exploring ? " · Auto" : ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let remaining = player.remainingText {
                Label(remaining, systemImage: "timer")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func section(_ title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.bottom, -6)
    }

    private func layer(_ number: Int, _ scene: Binding<NatureSound>, _ level: Binding<Double>) -> some View {
        HStack(spacing: 10) {
            Menu(scene.wrappedValue.title) {
                ForEach(NatureSound.allCases) { item in
                    Button(item.title) { scene.wrappedValue = item }
                }
            }
            .frame(width: 158)
            .accessibilityLabel("Sound layer \(number), \(scene.wrappedValue.title)")
            Slider(value: level, in: 0...1)
                .disabled(scene.wrappedValue == .none)
                .accessibilityLabel("Layer \(number) volume")
        }
        .controlSize(.small)
    }

    private func slider(_ title: String, _ icon: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 18)
            Text(title).font(.callout).frame(width: 82, alignment: .leading)
            Slider(value: value, in: 0...1).controlSize(.small)
        }
    }
}

struct Chip: View {
    let symbol: String
    let title: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 14))
                if let title { Text(title).font(.caption2).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, minHeight: title == nil ? 34 : 44)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
