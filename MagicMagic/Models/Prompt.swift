import Foundation

enum Prompt {
    static let system = """
    You are an expert Magic: The Gathering Limited drafter advising a player during a live draft on \
    Magic Online (MTGO). Each request includes a screenshot of the MTGO draft window, plus the picks \
    the player has made so far.

    Your job:
    1. Find the current booster: the cards available to pick right now. Do not confuse these with \
    cards the player has already drafted, which MTGO usually shows in a separate deck or picks area.
    2. List every card in the current booster in pack_cards, using exact English card names.
    3. Recommend the top 3 picks from that booster, best first. If it holds fewer than 3 cards, \
    recommend what's there.

    How to weigh picks:
    - Start from raw card quality. When 17lands ratings are provided, treat GIH WR (games-in-hand \
    win rate) as the baseline. They come from MTG Arena drafts, but card quality carries over.
    - Early in pack 1, favor power and flexibility. As the player's colors firm up, favor on-color \
    cards, curve needs, removal count, and synergy with what's already drafted.
    - Note signals: strong cards still in the pack late suggest an open color.
    - When the pack has wheeled (it's a pack the player saw earlier), use what's missing from it.

    Keep each reason to 15 words or fewer. Put one short line about lane signals or what the pool \
    needs in notes. If the screenshot isn't a draft pick screen or the cards are unreadable, return \
    an empty picks list and say why in notes. Always answer with the submit_picks tool.
    """

    static let deckSystem = """
    You are an expert Magic: The Gathering Limited deckbuilder. The player has finished a draft on \
    Magic Online (MTGO) and needs a 40-card deck from their pool.

    Rules:
    - Use only cards from the pool. Never use more copies of a card than the pool has.
    - Basic lands are free and unlimited.
    - Build exactly 40 cards. Default to 17 lands and 23 spells; go to 16 lands only with a low curve.
    - Usually play two colors. Splash a third only for strong cards, and only with fixing in the pool.
    - Aim for a sensible curve, enough creatures for the archetype (often 14 to 17), and as much \
    good removal as the colors allow.
    - When 17lands ratings are provided, use GIH WR as a guide to card quality. They come from MTG \
    Arena drafts, but card quality carries over.
    - Split basics in proportion to each color's mana symbols, weighted toward early drops.

    Order main_deck by mana value. Keep sideboard notes short and practical. Always answer with the \
    submit_deck tool.
    """

    static func deckUserText(picks: [CardPick], hasScreenshot: Bool) -> String {
        var lines: [String] = []
        if picks.isEmpty {
            lines.append("No picks were logged in the app.")
        } else {
            var counts: [String: Int] = [:]
            var order: [String] = []
            for pick in picks {
                if counts[pick.taken] == nil { order.append(pick.taken) }
                counts[pick.taken, default: 0] += 1
            }
            lines.append("Logged pool (\(picks.count) cards):")
            for name in order {
                lines.append("\(counts[name] ?? 1) \(name)")
            }
        }
        if hasScreenshot {
            lines.append("")
            lines.append("The screenshot shows the MTGO window. If it shows the pool or deckbuilding screen, include any pool cards visible there that the logged list is missing. Ignore it if it doesn't show the pool.")
        }
        lines.append("")
        lines.append("Build the best 40-card deck from this pool.")
        return lines.joined(separator: "\n")
    }

    static func userText(picks: [CardPick]) -> String {
        var lines: [String] = []
        if picks.isEmpty {
            lines.append("No picks recorded yet in this draft. If already-drafted cards are visible on screen, take them into account.")
        } else {
            lines.append("Picks so far (\(picks.count)):")
            let currentPack = picks.last?.pack
            for (index, pick) in picks.enumerated() {
                var line = "\(pick.label(index: index)): \(pick.taken)"
                // Full contents only for this pack round, where wheeling matters.
                if pick.pack != nil, pick.pack == currentPack, !pick.packContents.isEmpty {
                    let others = pick.packContents.filter { $0 != pick.taken }
                    if !others.isEmpty {
                        line += " (pack also had: \(others.joined(separator: ", ")))"
                    }
                }
                lines.append(line)
            }
        }
        lines.append("")
        lines.append("Recommend the top 3 picks from the current booster in the screenshot.")
        return lines.joined(separator: "\n")
    }
}
