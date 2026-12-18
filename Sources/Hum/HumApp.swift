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
        VStack(spacing: 10) {
            header

            HStack(spacing: 6) {
                ForEach(Mode.allCases) { m in
                    Chip(symbol: m.symbol, title: m.title, selected: player.mode == m) { player.mode = m }
                }
            }
            Text(player.mode.band)
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, -4)

            card {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(Track.allCases) { t in
                            Button { player.select(t) } label: {
                                Label(t.title, systemImage: t == player.track ? "checkmark" : t.symbol)
                            }
                        }
                    } label: { Label(player.track.title, systemImage: player.track.symbol).frame(maxWidth: .infinity, alignment: .leading) }
                    Menu(player.track.variationName(player.variation)) {
                        ForEach(0..<6, id: \.self) { i in
                            Button(player.track.variationName(i)) { player.choose(i) }
                        }
                    }
                    .fixedSize()
                    Button { player.shuffle() } label: { Image(systemName: "shuffle") }
                        .help("New arrangement of this track")
                }
                .controlSize(.regular)
                Text(player.track.subtitle).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars").foregroundStyle(player.exploring ? Color.accentColor : .secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Auto").font(.callout.weight(.medium))
                        Text("New track and layers every 5–8 min")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if player.exploring {
                        Button { player.nextVariation() } label: {
                            Label("Next", systemImage: "forward.fill").labelStyle(.titleAndIcon)
                        }
                        .controlSize(.small)
                        .help("Skip to the next variation now")
                        .disabled(!player.isPlaying)
                    }
                    Toggle("Auto", isOn: $player.exploring)
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                }
            }

            card {
                HStack {
                    Label("Sound layers", systemImage: "cloud.rain")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button { player.shuffleLayers() } label: { Label("Shuffle", systemImage: "shuffle") }
                        .buttonStyle(.borderless).controlSize(.small)
                        .help("Shuffle the sound layers")
                }
                layer(1, $player.nature, $player.natureLevel)
                layer(2, $player.second, $player.level2)
                layer(3, $player.third, $player.level3)
            }

            card {
                slider("Volume", "speaker.wave.2", $player.volume)
                slider("Music", "music.note", $player.musicLevel)
                slider("Noise", "wind", $player.ambience)
                slider("Modulation", "waveform.path.ecg", $player.intensity)
            }

            HStack(spacing: 10) {
                Image(systemName: "timer").foregroundStyle(.secondary)
                Menu(player.timerEnd == nil ? "Session timer" : "Timer running") {
                    ForEach([25, 50, 90, 120], id: \.self) { m in
                        Button("\(m) minutes") { player.startTimer(minutes: m) }
                    }
                    if player.timerEnd != nil {
                        Divider()
                        Button("Cancel timer") { player.cancelTimer() }
                    }
                }
                .menuStyle(.borderlessButton).fixedSize()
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
                .menuStyle(.borderlessButton).fixedSize()
            }
            .font(.callout)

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
                    .buttonStyle(.borderless)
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
        HStack(spacing: 14) {
            Button(action: player.toggle) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
                                                             startPoint: .top, endPoint: .bottom)))
                    .foregroundStyle(.white)
                    .shadow(color: Color.accentColor.opacity(player.isPlaying ? 0.5 : 0), radius: 8)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])

            VStack(alignment: .leading, spacing: 2) {
                Text("\(player.mode.title) · \(player.track.title)").font(.title3.weight(.semibold))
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

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }

    private func layer(_ number: Int, _ scene: Binding<NatureSound>, _ level: Binding<Double>) -> some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(NatureSound.allCases) { item in
                    Button { scene.wrappedValue = item } label: {
                        Label(item.title, systemImage: item == scene.wrappedValue ? "checkmark" : item.symbol)
                    }
                }
            } label: {
                Label(scene.wrappedValue.title, systemImage: scene.wrappedValue.symbol)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
