import Foundation

struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// One card the player actually took.
struct CardPick: Identifiable, Codable, Hashable {
    var id = UUID()
    var pack: Int?
    var pick: Int?
    var taken: String
    /// What was in the pack when it was taken (used for wheel tracking).
    var packContents: [String]

    func label(index: Int) -> String {
        if let pack, let pick { return "P\(pack)p\(pick)" }
        return "#\(index + 1)"
    }
}

struct Recommendation: Decodable, Equatable {
    let card: String
    let reason: String

    enum CodingKeys: String, CodingKey { case card, reason }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        card = try c.decode(String.self, forKey: .card)
        reason = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? ""
    }
}

/// Claude's read of the screenshot, returned through the submit_picks tool.
struct PackAnalysis: Decodable, Equatable {
    var packNumber: Int?
    var pickNumber: Int?
    var packCards: [String]
    var poolCardsVisible: [String]
    var picks: [Recommendation]
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case packNumber = "pack_number"
        case pickNumber = "pick_number"
        case packCards = "pack_cards"
        case poolCardsVisible = "pool_cards_visible"
        case picks
        case notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        packNumber = try? c.decodeIfPresent(Int.self, forKey: .packNumber)
        pickNumber = try? c.decodeIfPresent(Int.self, forKey: .pickNumber)
        packCards = (try? c.decodeIfPresent([String].self, forKey: .packCards)) ?? []
        poolCardsVisible = (try? c.decodeIfPresent([String].self, forKey: .poolCardsVisible)) ?? []
        picks = (try? c.decodeIfPresent([Recommendation].self, forKey: .picks)) ?? []
        notes = try? c.decodeIfPresent(String.self, forKey: .notes)
    }
}

struct DeckCard: Decodable, Equatable {
    let card: String
    let count: Int

    enum CodingKeys: String, CodingKey { case card, count }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        card = try c.decode(String.self, forKey: .card)
        count = max(1, (try? c.decodeIfPresent(Int.self, forKey: .count)) ?? 1)
    }
}

/// Claude's 40-card build, returned through the submit_deck tool.
struct DeckSuggestion: Decodable, Equatable {
    var archetype: String
    var mainDeck: [DeckCard]
    var basicLands: [DeckCard]
    var sideboard: [String]
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case archetype
        case mainDeck = "main_deck"
        case basicLands = "basic_lands"
        case sideboard
        case notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        archetype = (try? c.decodeIfPresent(String.self, forKey: .archetype)) ?? "Deck"
        mainDeck = (try? c.decodeIfPresent([DeckCard].self, forKey: .mainDeck)) ?? []
        basicLands = (try? c.decodeIfPresent([DeckCard].self, forKey: .basicLands)) ?? []
        sideboard = (try? c.decodeIfPresent([String].self, forKey: .sideboard)) ?? []
        notes = try? c.decodeIfPresent(String.self, forKey: .notes)
    }

    var spellCount: Int { mainDeck.reduce(0) { $0 + $1.count } }
    var landCount: Int { basicLands.reduce(0) { $0 + $1.count } }
    var totalCount: Int { spellCount + landCount }

    /// "1 Card Name" lines, the format MTGO and most deck sites accept.
    var exportText: String {
        (mainDeck + basicLands).map { "\($0.count) \($0.card)" }.joined(separator: "\n")
    }
}

enum AppPaths {
    static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MagicMagic", isDirectory: true)
    }
}

/// Keeps the current draft across app restarts.
enum DraftStorage {
    private static var url: URL { AppPaths.support.appendingPathComponent("draft.json") }

    static func load() -> [CardPick] {
        (try? JSONDecoder().decode([CardPick].self, from: Data(contentsOf: url))) ?? []
    }

    static func save(_ picks: [CardPick]) {
        try? FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(picks).write(to: url, options: .atomic)
    }
}

enum Stat {
    /// 17lands reports rates as fractions (0.583); show them as 58.3%.
    static func percent(_ value: Double) -> String {
        let pct = value <= 1 ? value * 100 : value
        return String(format: "%.1f%%", pct)
    }

    static func points(_ value: Double) -> String {
        let pts = abs(value) <= 1 ? value * 100 : value
        return String(format: "%+.1f", pts)
    }
}
