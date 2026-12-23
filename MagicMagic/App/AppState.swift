import AppKit
import Foundation

@MainActor
final class AppState: ObservableObject {
    enum Status: Equatable {
        case idle
        case capturing
        case thinking
        case error(String)
    }

    static let hotKeyLabel = "⌃⌥⌘P"

    @Published var status: Status = .idle
    @Published private(set) var analysis: PackAnalysis?
    @Published private(set) var picks: [CardPick] = []
    @Published private(set) var lastTaken: String?
    @Published private(set) var deck: DeckSuggestion?
    @Published private(set) var isBuildingDeck = false
    @Published private(set) var deckError: String?

    let settings = SettingsStore()
    let ratings = RatingsStore()
    private let windows = WindowManager()

    var isBusy: Bool { status == .capturing || status == .thinking }

    func launch() {
        picks = DraftStorage.load()
        if !settings.setCode.isEmpty {
            Task { await ratings.load(set: settings.setCode, format: settings.format, force: false) }
        }
        showPanel()
        if !settings.hasAPIKey { showSettings() }
    }

    func showPanel() { windows.showPanel(self) }
    func showSettings() { windows.showSettings(self) }

    func analyzeFromUI() {
        showPanel()
        Task { await analyze() }
    }

    func analyze() async {
        guard !isBusy, !isBuildingDeck else { return }
        guard let apiKey = settings.apiKey, !apiKey.isEmpty else {
            status = .error("Add your Anthropic API key in Settings.")
            showSettings()
            return
        }
        guard ScreenCapturer.hasPermission() else {
            ScreenCapturer.requestPermission()
            status = .error("Allow Screen Recording for MagicMagic in System Settings, then relaunch the app.")
            return
        }

        status = .capturing
        do {
            let image = try await ScreenCapturer.capture(target: settings.captureTarget)
            guard let jpeg = ImageEncoder.jpeg(from: image) else {
                throw AppError("Couldn't encode the screenshot.")
            }

            status = .thinking
            if !settings.setCode.isEmpty && !ratings.isLoaded(set: settings.setCode, format: settings.format) {
                await ratings.load(set: settings.setCode, format: settings.format, force: false)
            }

            let client = ClaudeClient(apiKey: apiKey, model: settings.model)
            let result = try await client.analyze(
                imageJPEG: jpeg,
                systemPrompt: Prompt.system,
                ratingsBlock: ratings.promptBlock(),
                userText: Prompt.userText(picks: picks)
            )
            analysis = result
            lastTaken = nil
            status = .idle
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    func showDeck() { windows.showDeck(self) }

    func buildDeckFromUI() {
        showDeck()
        Task { await buildDeck() }
    }

    /// Builds a 40-card deck from the logged picks, plus a screenshot in case the pool is on screen.
    func buildDeck() async {
        guard !isBuildingDeck, !isBusy else { return }
        guard let apiKey = settings.apiKey, !apiKey.isEmpty else {
            deckError = "Add your Anthropic API key in Settings."
            showSettings()
            return
        }

        isBuildingDeck = true
        deckError = nil
        defer { isBuildingDeck = false }

        // The screenshot is optional: without permission, build from the logged picks alone.
        var jpeg: Data?
        if ScreenCapturer.hasPermission(),
           let image = try? await ScreenCapturer.capture(target: settings.captureTarget) {
            jpeg = ImageEncoder.jpeg(from: image)
        }
        guard jpeg != nil || !picks.isEmpty else {
            deckError = "No picks logged and no screenshot available."
            return
        }

        do {
            if !settings.setCode.isEmpty && !ratings.isLoaded(set: settings.setCode, format: settings.format) {
                await ratings.load(set: settings.setCode, format: settings.format, force: false)
            }
            let client = ClaudeClient(apiKey: apiKey, model: settings.model)
            deck = try await client.buildDeck(
                imageJPEG: jpeg,
                systemPrompt: Prompt.deckSystem,
                ratingsBlock: ratings.promptBlock(),
                userText: Prompt.deckUserText(picks: picks, hasScreenshot: jpeg != nil)
            )
        } catch {
            deckError = error.localizedDescription
        }
    }

    func recordPick(_ card: String) {
        let name = card.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let pick = CardPick(
            pack: analysis?.packNumber,
            pick: analysis?.pickNumber,
            taken: name,
            packContents: analysis?.packCards ?? []
        )
        picks.append(pick)
        lastTaken = name
        analysis = nil
        DraftStorage.save(picks)
    }

    func undoLastPick() {
        guard !picks.isEmpty else { return }
        picks.removeLast()
        lastTaken = nil
        DraftStorage.save(picks)
    }

    func newDraft() {
        picks = []
        analysis = nil
        lastTaken = nil
        deck = nil
        deckError = nil
        status = .idle
        DraftStorage.save(picks)
    }
}
