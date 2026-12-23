import SwiftUI

/// The floating panel that sits next to the VM.
struct PanelView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject var settings: SettingsStore
    @ObservedObject var ratings: RatingsStore
    @State private var otherCard = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            statusLine
            if !settings.hasAPIKey {
                Button {
                    app.showSettings()
                } label: {
                    Label("Add your Anthropic API key", systemImage: "key")
                }
                .controlSize(.large)
            }
            if let analysis = app.analysis {
                results(analysis)
            } else {
                placeholder
            }
            Spacer(minLength: 0)
            poolSection
            Divider()
            controls
        }
        .padding(12)
        .frame(minWidth: 300, idealWidth: 340, minHeight: 360)
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(pickTitle).font(.headline)
            Spacer()
            Text("\(app.picks.count) picked")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                settings.fadePanel.toggle()
            } label: {
                Image(systemName: settings.fadePanel ? "circle.dotted" : "circle.lefthalf.filled")
            }
            .buttonStyle(.borderless)
            .help(settings.fadePanel ? "Stop fading the panel" : "Fade the panel when it's idle. Point at it to see it.")
            Button {
                app.togglePanels()
            } label: {
                Image(systemName: "eye.slash")
            }
            .buttonStyle(.borderless)
            .help("Hide. Press \(AppState.hideHotKeyLabel) to bring it back.")
        }
    }

    private var pickTitle: String {
        if let analysis = app.analysis, let pack = analysis.packNumber, let pick = analysis.pickNumber {
            return "Pack \(pack) · Pick \(pick)"
        }
        return "Pick \(app.picks.count + 1)"
    }

    @ViewBuilder
    private var statusLine: some View {
        switch app.status {
        case .idle:
            EmptyView()
        case .capturing:
            Label("Capturing…", systemImage: "camera.viewfinder")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .thinking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Thinking…").font(.callout).foregroundStyle(.secondary)
            }
        case .error(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if let taken = app.lastTaken {
            Text("Took \(taken). Analyze the next pack when it's up.")
                .foregroundStyle(.secondary)
        } else if app.status == .idle {
            Text("With a pack on screen, press \(AppState.hotKeyLabel) or Analyze.")
                .foregroundStyle(.secondary)
        }
        if app.picks.count >= 40 {
            Button {
                app.openDeck()
            } label: {
                Label(app.deck == nil ? "Draft done? Build your deck" : "Show your deck",
                      systemImage: "rectangle.stack")
            }
            .controlSize(.large)
        }
    }

    private func results(_ analysis: PackAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let notes = analysis.notes, !notes.isEmpty {
                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if analysis.picks.isEmpty {
                Text("No picks. Couldn't read a pack.").foregroundStyle(.secondary)
            } else {
                Text(viableSummary(analysis))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(analysis.picks.enumerated()), id: \.offset) { index, recommendation in
                            PickRow(
                                rank: index + 1,
                                recommendation: recommendation,
                                rating: ratings.rating(for: recommendation.card)
                            ) {
                                app.recordPick(recommendation.card)
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
            HStack {
                TextField("Took something else…", text: $otherCard)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(recordOther)
                Button("Record", action: recordOther)
                    .disabled(otherCard.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("Click the card you took to log it.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var poolSection: some View {
        if !app.picks.isEmpty {
            DisclosureGroup("Pool (\(app.picks.count))") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(app.picks.enumerated()), id: \.element.id) { index, pick in
                            Text("\(pick.label(index: index))  \(pick.taken)")
                                .font(.caption)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: 140)
            }
            .font(.callout)
        }
    }

    private var controls: some View {
        HStack {
            Button {
                app.analyzeFromUI()
            } label: {
                Label("Analyze", systemImage: "sparkles")
            }
            .disabled(app.isBusy)

            Button("Undo Pick") { app.undoLastPick() }
                .disabled(app.picks.isEmpty)

            Spacer()

            Button {
                app.openDeck()
            } label: {
                Image(systemName: "rectangle.stack")
            }
            .help("Build Deck")

            Button("New Draft") { app.newDraft() }
                .disabled(app.picks.isEmpty && app.analysis == nil && app.deck == nil)

            Button {
                app.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Settings")
        }
    }

    private func viableSummary(_ analysis: PackAnalysis) -> String {
        let viable = analysis.picks.count
        let noun = viable == 1 ? "viable pick" : "viable picks"
        guard !analysis.packCards.isEmpty else { return "\(viable) \(noun)" }
        return "\(viable) \(noun) of \(analysis.packCards.count) cards"
    }

    private func recordOther() {
        app.recordPick(otherCard)
        otherCard = ""
    }
}

struct PickRow: View {
    let rank: Int
    let recommendation: Recommendation
    let rating: CardRating?
    let onTake: () -> Void

    var body: some View {
        Button(action: onTake) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(rank)")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(rank == 1 ? Color.accentColor : Color.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(recommendation.card).font(.body.weight(.semibold))
                        Spacer(minLength: 6)
                        if let gih = rating?.gihWR {
                            Text("GIH \(Stat.percent(gih))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !recommendation.reason.isEmpty {
                        Text(recommendation.reason)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help("I took this one")
    }
}
