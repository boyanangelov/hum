import Foundation

extension Track {
    var stepsPerBar: Int { self == .classical || self == .organic ? 12 : 16 }

    // Compatible neighbours for Explore, ordered by rhythmic feel.
    var neighbours: [Track] {
        switch self {
        case .berlin, .pulse, .glitch: [.berlin, .pulse, .glitch, .dub, .downtempo]
        case .lofi, .tape, .chill, .downtempo, .dub: [.lofi, .chill, .tape, .downtempo, .dub, .jazz, .dream]
        case .jazz, .bossa, .organic, .acoustic: [.jazz, .bossa, .organic, .acoustic, .chill, .tokyo]
        case .library, .classical, .piano, .nordic: [.library, .classical, .piano, .nordic, .ambient, .acoustic]
        default: [.ambient, .dream, .space, .drone, .nordic, .tokyo]
        }
    }

    static let variationNames = ["Origin", "Velvet", "Timber", "Afterglow", "Still", "Prism"]
    static let lofiNames = ["Midnight", "Sunday", "Balcony", "Subway", "Bookshop", "Daydream"]
    func variationName(_ index: Int) -> String {
        (self == .lofi ? Self.lofiNames : Self.variationNames)[index]
    }

    // Arranged in persisted track order. Each row specifies the defining voice of six mixes.
    static let colours: [[Instrument]] = [
        [.bell, .viola, .harp, .organ, .flute, .vibraphone],
        [.ep, .upright, .nylon, .analog, .piano, .wurli],
        [.piano, .felt, .upright, .ep, .harp, .vibraphone],
        [.arp, .wurli, .wood, .analog, .organ, .kalimba],
        [.bell, .cello, .reed, .organ, .viola, .vibraphone],
        [.ep, .felt, .harp, .wurli, .organ, .vibraphone],
        [.piano, .ep, .steel, .wurli, .upright, .wood],
        [.ep, .wurli, .nylon, .analog, .organ, .wood],
        [.nylon, .harp, .steel, .kalimba, .upright, .wood],
        [.analog, .organ, .wood, .arp, .wurli, .vibraphone],
        [.upright, .ep, .nylon, .wurli, .piano, .vibraphone],
        [.piano, .felt, .harp, .upright, .viola, .vibraphone],
        [.wurli, .ep, .steel, .analog, .upright, .organ],
        [.harp, .felt, .kalimba, .nylon, .wood, .vibraphone],
        [.organ, .viola, .harp, .analog, .flute, .bell],
        [.wood, .kalimba, .nylon, .harp, .steel, .vibraphone],
        [.organ, .wurli, .steel, .analog, .ep, .wood],
        [.reed, .viola, .harp, .upright, .flute, .cello],
        [.arp, .wurli, .kalimba, .analog, .wood, .bell],
        [.felt, .piano, .harp, .ep, .upright, .vibraphone],
        [.nylon, .ep, .steel, .upright, .harp, .vibraphone]
    ]

    // Diatonic degrees. The seven-note mode is still used for voice leading.
    static let routes: [[Int]] = [
        [0,0,5,3,0,0,2,4], [0,5,1,4,2,5,1,4], [0,4,5,2,3,0,3,4],
        [0,2,3,1,0,5,3,4], [0,3,0,4,5,3,4,0], [0,0,3,3,5,5,0,0],
        [0,3,5,4,0,2,3,4], [0,0,3,4,0,5,3,3], [0,2,5,1,3,0,1,4],
        [0,5,0,2,3,3,1,4], [0,4,3,0,5,2,3,0], [0,1,2,5,1,4,0,4]
    ]
    static let scales = [[0,2,3,5,7,9,10], [0,2,4,5,7,9,11], [0,2,3,5,7,8,10],
                         [0,2,4,6,7,9,11], [0,2,4,5,7,9,10]]
    static let pentatonic = [0, 2, 4, 7, 9]
    /// Relative trim for substitutions that change the average level of the arrangement.
    func trim(_ variation: Int) -> Double {
        switch (self, variation) {
        case (.acoustic, 1): 0.66
        case (.acoustic, 2): 0.82
        case (.acoustic, 3): 0.72
        case (.acoustic, 4), (.acoustic, 5), (.piano, 3): 0.55
        case (.piano, 2), (.piano, 4), (.chill, 5): 0.83
        case (.chill, 1): 0.72
        case (.organic, 1...5): 1.26
        default: 1
        }
    }

    static let tempos = [1.0, 0.94, 1.04, 1.08, 0.9, 1.02]
    static let tones = [1.0, 0.78, 1.08, 0.87, 0.7, 1.14]
}
