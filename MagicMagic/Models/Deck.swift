import Foundation

/// Card-name matching shared by ratings lookup and deck checks.
enum CardName {
    static func normalize(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Equal names, or one is the front face of the other ("A" vs "A // B").
    static func matches(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        return x == y || x.hasPrefix(y + " // ") || y.hasPrefix(x + " // ")
    }

    static func isBasic(_ name: String) -> Bool {
        ["plains", "island", "swamp", "mountain", "forest"].contains(normalize(name))
    }

    /// Counts per name, in first-seen order.
    static func grouped(_ names: [String]) -> [(name: String, count: Int)] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for name in names {
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }
        return order.map { ($0, counts[$0]!) }
    }
}

struct DeckCard: Codable, Hashable {
    enum Kind: String, Codable { case creature, noncreature, land }

    var card: String
    var count: Int
    var manaValue: Int?
    var kind: Kind

    enum CodingKeys: String, CodingKey {
        case card, count, kind
        case manaValue = "mana_value"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        card = try c.decode(String.self, forKey: .card)
        count = max(1, (try? c.decodeIfPresent(Int.self, forKey: .count)) ?? 1)
        manaValue = try? c.decodeIfPresent(Int.self, forKey: .manaValue)
        let rawKind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? ""
        kind = Kind(rawValue: rawKind) ?? .noncreature
    }
}

struct BasicLands: Codable, Hashable {
    var plains = 0
    var island = 0
    var swamp = 0
    var mountain = 0
    var forest = 0

    enum CodingKeys: String, CodingKey { case plains, island, swamp, mountain, forest }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read(_ key: CodingKeys) -> Int { max(0, (try? c.decodeIfPresent(Int.self, forKey: key)) ?? 0) }
        plains = read(.plains)
        island = read(.island)
        swamp = read(.swamp)
        mountain = read(.mountain)
        forest = read(.forest)
    }

    var total: Int { plains + island + swamp + mountain + forest }

    /// Non-zero basics, e.g. [("Island", 8), ("Swamp", 9)].
    var entries: [(name: String, count: Int)] {
        [("Plains", plains), ("Island", island), ("Swamp", swamp), ("Mountain", mountain), ("Forest", forest)]
            .filter { $0.1 > 0 }
    }
}

struct DeckSuggestion: Codable, Hashable {
    var card: String
    var reason: String
}

/// Claude's 40-card build, returned through the submit_deck tool and saved between launches.
struct DeckBuild: Codable, Equatable {
    var colors: String
    var archetype: String
    var mainDeck: [DeckCard]
    var basics: BasicLands
    var sideboardOptions: [DeckSuggestion]
    var plan: String
    /// Pool cards Claude read from the MTGO window that weren't logged, one entry per copy.
    var screenCards: [String]
    /// How many picks were logged when this was built (set locally, not by Claude).
    var builtFromPicks: Int

    enum CodingKeys: String, CodingKey {
        case colors, archetype, plan
        case mainDeck = "main_deck"
        case basics = "basic_lands"
        case sideboardOptions = "sideboard_options"
        case screenCards = "cards_from_screen"
        case builtFromPicks = "built_from_picks"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        colors = (try? c.decodeIfPresent(String.self, forKey: .colors)) ?? ""
        archetype = (try? c.decodeIfPresent(String.self, forKey: .archetype)) ?? ""
        mainDeck = Self.merged((try? c.decodeIfPresent([DeckCard].self, forKey: .mainDeck)) ?? [])
        basics = (try? c.decodeIfPresent(BasicLands.self, forKey: .basics)) ?? BasicLands()
        sideboardOptions = Array(((try? c.decodeIfPresent([DeckSuggestion].self, forKey: .sideboardOptions)) ?? []).prefix(5))
        plan = (try? c.decodeIfPresent(String.self, forKey: .plan)) ?? ""
        screenCards = ((try? c.decodeIfPresent([String].self, forKey: .screenCards)) ?? [])
            .filter { !CardName.isBasic($0) }
        builtFromPicks = (try? c.decodeIfPresent(Int.self, forKey: .builtFromPicks)) ?? 0
    }

    /// Screen cards still missing from the log. Any logged since this build no longer count,
    /// so a card isn't in the pool twice.
    func unloggedScreenCards(picks: [String]) -> [String] {
        var remaining = screenCards
        for name in picks.dropFirst(builtFromPicks) {
            if let i = remaining.firstIndex(where: { CardName.matches($0, name) }) {
                remaining.remove(at: i)
            }
        }
        return remaining
    }

    var total: Int { mainDeck.reduce(0) { $0 + $1.count } + basics.total }
    var landCount: Int { cards(.land).reduce(0) { $0 + $1.count } + basics.total }
    var spellCount: Int { total - landCount }

    func cards(_ kind: DeckCard.Kind) -> [DeckCard] {
        mainDeck.filter { $0.kind == kind }
            .sorted { ($0.manaValue ?? 99, $0.card) < ($1.manaValue ?? 99, $1.card) }
    }

    /// Non-land counts by mana value, 0 through 6 (6 means 6+).
    var curve: [Int] {
        var buckets = Array(repeating: 0, count: 7)
        for entry in mainDeck where entry.kind != .land {
            buckets[min(max(entry.manaValue ?? 0, 0), 6)] += entry.count
        }
        return buckets
    }

    /// Claude sometimes lists a card twice instead of raising its count.
    private static func merged(_ cards: [DeckCard]) -> [DeckCard] {
        var result: [DeckCard] = []
        for card in cards {
            if let i = result.firstIndex(where: { CardName.matches($0.card, card.card) }) {
                result[i].count += card.count
            } else {
                result.append(card)
            }
        }
        return result
    }
}

/// Checks a build against the pool: logged picks plus cards read from the screen.
struct DeckCheck {
    let sideboard: [(name: String, count: Int)]
    let problems: [String]

    init(deck: DeckBuild, pool: [String]) {
        var remaining = pool
        var missing: [String] = []
        for entry in deck.mainDeck {
            for _ in 0..<entry.count {
                if let i = remaining.firstIndex(where: { CardName.matches($0, entry.card) }) {
                    remaining.remove(at: i)
                } else if !missing.contains(entry.card) {
                    missing.append(entry.card)
                }
            }
        }
        sideboard = CardName.grouped(remaining)

        var problems: [String] = []
        if deck.total != 40 {
            problems.append("This build has \(deck.total) cards, not 40.")
        }
        if !missing.isEmpty {
            problems.append("Not in your pool: \(missing.joined(separator: ", ")).")
        }
        self.problems = problems
    }
}

/// Keeps the last deck build across app restarts.
enum DeckStorage {
    private static var url: URL { AppPaths.support.appendingPathComponent("deck.json") }

    static func load() -> DeckBuild? {
        try? JSONDecoder().decode(DeckBuild.self, from: Data(contentsOf: url))
    }

    static func save(_ deck: DeckBuild?) {
        guard let deck else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(deck).write(to: url, options: .atomic)
    }
}
