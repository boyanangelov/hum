import Foundation

@MainActor
func verifyPlayer() {
    let name = "Hum.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let player = Player(defaults: defaults)
    player.select(.jazz)
    player.mode = .relax
    player.choose(3)
    player.nature = .tent
    player.second = .underwater
    player.third = .cathedral
    player.level3 = 0.23
    player.musicLevel = 0.59
    player.favourite()
    let seed = player.seed
    player.shuffle()
    precondition(player.seed != seed && player.variation != 3)
    let fresh = Player(defaults: defaults)
    precondition(fresh.favourites.count == 1)
    fresh.select(.space)
    fresh.third = .none
    fresh.exploring = true
    fresh.volume = 0.17
    fresh.recall(fresh.favourites[0])
    precondition(fresh.seed == seed && fresh.track == .jazz && fresh.mode == .relax)
    precondition(fresh.nature == .tent && fresh.second == .underwater && fresh.third == .cathedral)
    precondition(fresh.level3 == 0.23 && fresh.musicLevel == 0.59 && fresh.volume == 0.17)
    precondition(!fresh.exploring)
    fresh.remove(fresh.favourites[0])
    precondition(fresh.favourites.isEmpty)
    print("Shuffle and favourite persistence passed")
}
MainActor.assumeIsolated { verifyPlayer() }
