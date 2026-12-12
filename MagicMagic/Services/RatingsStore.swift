import Foundation

struct CardRating: Codable {
    let name: String
    let color: String?
    let rarity: String?
    /// Games-in-hand win rate (fraction).
    let gihWR: Double?
    /// Average last seen at (pick position).
    let alsa: Double?
    /// Improvement when drawn (fraction).
    let iwd: Double?

    enum CodingKeys: String, CodingKey {
        case name, color, rarity
        case gihWR = "ever_drawn_win_rate"
        case alsa = "avg_seen"
        case iwd = "drawn_improvement_win_rate"
    }
}

/// Downloads and caches 17lands card ratings for one set + format.
@MainActor
final class RatingsStore: ObservableObject {
    @Published private(set) var status = "No ratings loaded"
    @Published private(set) var loadedKey: String?

    private var byName: [String: CardRating] = [:]
    private var cards: [CardRating] = []
    private var setLabel = ""

    func isLoaded(set: String, format: String) -> Bool {
        loadedKey == Self.key(Self.clean(set), format)
    }

    func load(set rawSet: String, format: String, force: Bool) async {
        let set = Self.clean(rawSet)
        guard !set.isEmpty else {
            status = "Enter a set code"
            return
        }
        let key = Self.key(set, format)
        let file = AppPaths.support.appendingPathComponent("ratings-\(key).json")

        if !force, let cached = Self.readCache(file, maxAge: 24 * 3600) {
            apply(cached, key: key, label: "\(set) \(format)")
            status = "\(cached.count) cards (cached)"
            return
        }

        status = "Downloading…"
        do {
            var components = URLComponents(string: "https://www.17lands.com/card_ratings/data")!
            components.queryItems = [
                URLQueryItem(name: "expansion", value: set),
                URLQueryItem(name: "format", value: format),
                URLQueryItem(name: "start_date", value: "2020-01-01"),
                URLQueryItem(name: "end_date", value: Self.today()),
            ]
            var request = URLRequest(url: components.url!)
            request.timeoutInterval = 30
            request.setValue("MagicMagic/0.1 (personal draft helper)", forHTTPHeaderField: "User-Agent")

            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw AppError("17lands returned HTTP \(code)") }

            let downloaded = try JSONDecoder().decode([CardRating].self, from: data)
            guard !downloaded.isEmpty else {
                status = "No 17lands data for \(set) \(format) yet"
                return
            }
            try? FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
            try? JSONEncoder().encode(downloaded).write(to: file, options: .atomic)
            apply(downloaded, key: key, label: "\(set) \(format)")
            status = "\(downloaded.count) cards loaded"
        } catch {
            if let stale = Self.readCache(file, maxAge: .infinity) {
                apply(stale, key: key, label: "\(set) \(format)")
                status = "Using older cached ratings (\(error.localizedDescription))"
            } else {
                status = "Download failed: \(error.localizedDescription)"
            }
        }
    }

    func rating(for cardName: String) -> CardRating? {
        let key = Self.normalize(cardName)
        if let hit = byName[key] { return hit }
        // Claude may give only the front face of a double-faced card.
        return byName.first(where: { $0.key.hasPrefix(key + " // ") })?.value
    }

    /// Ratings table for the system prompt, best GIH WR first.
    func promptBlock() -> String? {
        guard !cards.isEmpty else { return nil }
        let sorted = cards.sorted { ($0.gihWR ?? -1) > ($1.gihWR ?? -1) }
        var lines = [
            "17lands ratings for \(setLabel). GIH WR = win rate in games where the card was drawn. "
                + "ALSA = average pick position when last seen. IWD = win-rate change when drawn, in points.",
            "name | GIH WR | ALSA | IWD",
        ]
        for card in sorted {
            let gih = card.gihWR.map(Stat.percent) ?? "-"
            let alsa = card.alsa.map { String(format: "%.1f", $0) } ?? "-"
            let iwd = card.iwd.map(Stat.points) ?? "-"
            lines.append("\(card.name) | \(gih) | \(alsa) | \(iwd)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private func apply(_ ratings: [CardRating], key: String, label: String) {
        cards = ratings
        var map: [String: CardRating] = [:]
        for rating in ratings { map[Self.normalize(rating.name)] = rating }
        byName = map
        setLabel = label
        loadedKey = key
    }

    private static func readCache(_ file: URL, maxAge: TimeInterval) -> [CardRating]? {
        guard
            let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
            let modified = attributes[.modificationDate] as? Date,
            Date().timeIntervalSince(modified) < maxAge,
            let data = try? Data(contentsOf: file),
            let cards = try? JSONDecoder().decode([CardRating].self, from: data),
            !cards.isEmpty
        else { return nil }
        return cards
    }

    private static func clean(_ set: String) -> String {
        set.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private static func key(_ set: String, _ format: String) -> String { "\(set)-\(format)" }

    private static func normalize(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func today() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}
