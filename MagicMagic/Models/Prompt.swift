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
    3. List every viable pick from that booster, best first. A viable pick is any card a strong \
    drafter would seriously consider taking here, given the pick number and the player's pool. \
    Leave out cards that are clearly worse than the rest: filler, unplayables, and off-color cards \
    once the player's colors are set. Expect more viable picks early in pack 1, while colors are \
    open, and fewer late in a pack. If the booster has any cards, list at least one.

    How to weigh picks:
    - Start from raw card quality. When 17lands ratings are provided, treat GIH WR (games-in-hand \
    win rate) as the baseline. They come from MTG Arena drafts, but card quality carries over.
    - Early in pack 1, favor power and flexibility. As the player's colors firm up, favor on-color \
    cards, curve needs, removal count, and synergy with what's already drafted.
    - Note signals: strong cards still in the pack late suggest an open color.
    - When the pack has wheeled (it's a pack the player saw earlier), use what's missing from it.

    Keep each reason to 15 words or fewer, and say why it ranks where it does. Put one short line about lane signals or what the pool \
    needs in notes. If the screenshot isn't a draft pick screen or the cards are unreadable, return \
    an empty picks list and say why in notes. Always answer with the submit_picks tool.
    """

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
        lines.append("List every viable pick from the current booster in the screenshot, best first.")
        return lines.joined(separator: "\n")
    }

    // MARK: - Deckbuilding

    static let deckSystem = """
    You are an expert Magic: The Gathering Limited player helping a player build a 40-card deck \
    from their Magic Online (MTGO) draft pool. The request lists the cards they drafted, with \
    17lands ratings where available.

    Build the strongest 40-card deck:
    - Use only cards from the pool, and no more copies than the pool has. Basic lands are unlimited.
    - Usually 17 lands and 23 spells. Use 16 lands for a low, aggressive curve, 18 for a top-heavy \
    deck or a real splash.
    - Usually two colors. Splash a third only for strong payoffs with fixing in the pool, and keep \
    splash cards to two or three.
    - Aim for about 14 to 17 creatures unless the deck has a clear non-creature plan, a smooth curve \
    with enough 2-drops, and as much good removal as the colors allow.
    - Treat GIH WR as the baseline for card quality. It comes from MTG Arena drafts, but card \
    quality carries over. Let curve and synergy outweigh small rating gaps.
    - Split basics by the colored mana the spells need, leaning toward the color of the early drops.
    - Nonbasic lands from the pool go in main_deck with kind "land". Basics go only in basic_lands. \
    main_deck counts plus basic_lands must total exactly 40.

    The pool is what the player logged during the draft and may be missing a few picks. If a \
    screenshot is included and shows the player's pool or MTGO's deckbuilding screen, compare it \
    with the listed pool. Put each card copy the list is missing in cards_from_screen, and treat \
    those cards as part of the pool. Only include cards you can read clearly. Never include basic \
    lands, cards already listed, or cards from a booster still being drafted. If the screenshot \
    doesn't show the pool, ignore it and leave cards_from_screen empty.

    If the pool is too thin for a full deck, build the best 40 you can and say what's short in plan.

    If the player asks for a change, make it. If it makes the deck worse, say why in plan. \
    Always answer with the submit_deck tool.
    """

    static func deckUserText(
        pool: [String],
        rating: (String) -> CardRating?,
        previous: DeckBuild?,
        request: String?,
        hasScreenshot: Bool
    ) -> String {
        var lines = ["Draft pool (\(pool.count) cards). name | color | rarity | GIH WR | IWD:"]
        for (name, count) in CardName.grouped(pool) {
            let prefix = count > 1 ? "\(count)x " : ""
            if let r = rating(name) {
                let gih = r.gihWR.map(Stat.percent) ?? "-"
                let iwd = r.iwd.map(Stat.points) ?? "-"
                lines.append("\(prefix)\(name) | \(r.color ?? "-") | \(r.rarity ?? "-") | \(gih) | \(iwd)")
            } else {
                lines.append("\(prefix)\(name) | no rating")
            }
        }

        if hasScreenshot {
            lines.append("")
            lines.append("The screenshot shows the MTGO window right now. Check it for pool cards missing from the list above.")
        }

        if let previous, let request, !request.isEmpty {
            lines.append("")
            lines.append("Your previous build (\(previous.archetype)):")
            for entry in previous.mainDeck {
                lines.append("\(entry.count) \(entry.card)")
            }
            for (name, count) in previous.basics.entries {
                lines.append("\(count) \(name)")
            }
            lines.append("")
            lines.append("The player asks: \(request)")
            lines.append("Rebuild the deck with that in mind.")
        } else {
            lines.append("")
            lines.append("Build the best 40-card deck from this pool.")
        }
        return lines.joined(separator: "\n")
    }
}
