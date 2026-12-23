import AppKit
import SwiftUI

/// The floating deck panel: Claude's 40-card build from the drafted pool.
struct DeckView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject var ratings: RatingsStore
    @State private var request = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            statusLine
            if let deck = app.deck {
                let check = DeckCheck(deck: deck, pool: app.pool + app.screenCards)
                header(deck)
                ScrollView {
                    deckBody(deck, check: check)
                        .padding(.trailing, 4)
                }
                Divider()
                controls(deck, check: check)
            } else {
                emptyState
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(minWidth: 320, idealWidth: 380, minHeight: 420)
    }

    // MARK: - Sections

    @ViewBuilder
    private var statusLine: some View {
        switch app.deckStatus {
        case .capturing, .thinking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(app.picks.isEmpty ? "Building from the MTGO window…" : "Building from \(app.picks.count) picks…").font(.callout).foregroundStyle(.secondary)
            }
        case .error(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        case .idle:
            EmptyView()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !app.isBuildingDeck {
            Text(app.picks.isEmpty
                 ? "No picks logged. Open MTGO's deckbuilding screen and Claude will read your pool from it."
                 : "Build a 40-card deck from your \(app.picks.count) logged picks. Open MTGO's deckbuilding screen first to fill in any you missed.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                app.buildDeckFromUI()
            } label: {
                Label("Build Deck", systemImage: "sparkles")
            }
        }
    }

    private func header(_ deck: DeckBuild) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(deck.archetype.isEmpty ? deck.colors : deck.archetype).font(.headline)
                Spacer()
                Text("\(deck.total) cards")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(deck.total == 40 ? Color.secondary : Color.orange)
            }
            Text("\(deck.colors) · \(deck.spellCount) spells · \(deck.landCount) lands")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func deckBody(_ deck: DeckBuild, check: DeckCheck) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if deck.builtFromPicks != app.picks.count {
                Label("Your pool changed since this build. Rebuild to include it.",
                      systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            ForEach(check.problems, id: \.self) { problem in
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !app.screenCards.isEmpty {
                Label("Read from screen, not logged: \(screenCardList)", systemImage: "eye")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !deck.plan.isEmpty {
                Text(deck.plan)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }

            CurveView(curve: deck.curve)

            cardSection("Creatures", deck.cards(.creature))
            cardSection("Noncreature spells", deck.cards(.noncreature))
            landSection(deck)

            if !deck.sideboardOptions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Sideboard options", count: nil)
                    ForEach(deck.sideboardOptions, id: \.self) { option in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.card).font(.callout.weight(.semibold))
                            if !option.reason.isEmpty {
                                Text(option.reason)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }

            if !check.sideboard.isEmpty {
                DisclosureGroup("Rest of pool (\(check.sideboard.reduce(0) { $0 + $1.count }))") {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(check.sideboard, id: \.name) { entry in
                            CardLine(count: entry.count, name: entry.name, manaValue: nil,
                                     rating: ratings.rating(for: entry.name))
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func cardSection(_ title: String, _ cards: [DeckCard]) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                sectionTitle(title, count: cards.reduce(0) { $0 + $1.count })
                ForEach(cards, id: \.card) { entry in
                    CardLine(count: entry.count, name: entry.card, manaValue: entry.manaValue,
                             rating: ratings.rating(for: entry.card))
                }
            }
        }
    }

    private func landSection(_ deck: DeckBuild) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionTitle("Lands", count: deck.landCount)
            ForEach(deck.cards(.land), id: \.card) { entry in
                CardLine(count: entry.count, name: entry.card, manaValue: nil,
                         rating: ratings.rating(for: entry.card))
            }
            ForEach(deck.basics.entries, id: \.name) { basic in
                CardLine(count: basic.count, name: basic.name, manaValue: nil, rating: nil)
            }
        }
    }

    private func sectionTitle(_ title: String, count: Int?) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            if let count {
                Text("\(count)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func controls(_ deck: DeckBuild, check: DeckCheck) -> some View {
        VStack(spacing: 8) {
            HStack {
                TextField("Ask for a change, e.g. more aggressive…", text: $request)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(rebuild)
                Button("Rebuild", action: rebuild)
                    .disabled(app.isBuildingDeck)
            }
            HStack {
                Button {
                    copyList(deck, sideboard: check.sideboard)
                } label: {
                    Label("Copy List", systemImage: "doc.on.doc")
                }
                .help("Copy the deck as text: main deck, a blank line, then the rest of the pool")
                Spacer()
                Text(app.settings.model)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var screenCardList: String {
        CardName.grouped(app.screenCards)
            .map { $0.count > 1 ? "\($0.count) \($0.name)" : $0.name }
            .joined(separator: ", ")
    }

    // MARK: - Actions

    private func rebuild() {
        guard !app.isBuildingDeck else { return }
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        app.buildDeckFromUI(request: text.isEmpty ? nil : text)
        request = ""
    }

    private func copyList(_ deck: DeckBuild, sideboard: [(name: String, count: Int)]) {
        var lines = deck.mainDeck.map { "\($0.count) \($0.card)" }
        lines += deck.basics.entries.map { "\($0.count) \($0.name)" }
        if !sideboard.isEmpty {
            lines.append("")
            lines += sideboard.map { "\($0.count) \($0.name)" }
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }
}

/// One row: "2  Card Name        3  58.1%".
private struct CardLine: View {
    let count: Int
    let name: String
    let manaValue: Int?
    let rating: CardRating?

    var body: some View {
        HStack(spacing: 6) {
            Text("\(count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .trailing)
            Text(name).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if let manaValue {
                Text("\(manaValue)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Text(rating?.gihWR.map(Stat.percent) ?? "")
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .frame(width: 44, alignment: .trailing)
        }
        .font(.callout)
        .help(rating?.gihWR.map { "GIH WR \(Stat.percent($0))" } ?? "No 17lands rating")
    }
}

/// Mana curve of the non-land cards, 0 through 6+.
private struct CurveView: View {
    let curve: [Int]

    var body: some View {
        let peak = max(curve.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(curve.enumerated()), id: \.offset) { value, count in
                VStack(spacing: 2) {
                    Text(count > 0 ? "\(count)" : "")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.accentColor.opacity(count > 0 ? 0.7 : 0.15))
                        .frame(height: max(2, CGFloat(count) / CGFloat(peak) * 36))
                    Text(value == 6 ? "6+" : "\(value)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mana curve: " + curve.enumerated()
            .map { "\($0.element) at \($0.offset == 6 ? "6 or more" : String($0.offset))" }
            .joined(separator: ", "))
    }
}
