import AppKit
import SwiftUI

/// Shows Claude's 40-card build from the drafted pool.
struct DeckView: View {
    @EnvironmentObject private var app: AppState
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if app.isBuildingDeck {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Building deck…").foregroundStyle(.secondary)
                }
            }
            if let error = app.deckError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let deck = app.deck {
                deckContent(deck)
            } else if !app.isBuildingDeck {
                Text("When the draft is done, open MTGO's deckbuilding screen and click Build Deck.")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            Divider()
            HStack {
                Button {
                    app.buildDeckFromUI()
                } label: {
                    Label(app.deck == nil ? "Build Deck" : "Rebuild", systemImage: "rectangle.stack")
                }
                .disabled(app.isBuildingDeck || app.isBusy)

                Spacer()

                if let deck = app.deck {
                    Button(copied ? "Copied" : "Copy List") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(deck.exportText, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                }
            }
        }
        .padding(12)
        .frame(minWidth: 320, minHeight: 420)
    }

    private func deckContent(_ deck: DeckSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(deck.archetype).font(.headline)
                Spacer()
                Text("\(deck.totalCount) cards")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(deck.totalCount == 40 ? Color.secondary : Color.orange)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    section("Spells (\(deck.spellCount))", cards: deck.mainDeck)
                    section("Lands (\(deck.landCount))", cards: deck.basicLands)

                    if !deck.sideboard.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Sideboard").font(.subheadline.weight(.semibold))
                            ForEach(Array(deck.sideboard.enumerated()), id: \.offset) { _, line in
                                Text("• \(line)")
                                    .font(.callout)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    if let notes = deck.notes, !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Notes").font(.subheadline.weight(.semibold))
                            Text(notes)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func section(_ title: String, cards: [DeckCard]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold))
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                HStack(spacing: 8) {
                    Text("\(card.count)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 18, alignment: .trailing)
                    Text(card.card)
                }
                .font(.callout)
            }
        }
    }
}
