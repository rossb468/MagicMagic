import AppKit
import Combine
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
    static let hideHotKeyLabel = "⌃⌥⌘H"

    @Published var status: Status = .idle
    @Published private(set) var analysis: PackAnalysis?
    @Published private(set) var picks: [CardPick] = []
    @Published private(set) var lastTaken: String?
    @Published private(set) var deck: DeckBuild?
    @Published private(set) var deckStatus: Status = .idle

    let settings = SettingsStore()
    let ratings = RatingsStore()
    private let windows = WindowManager()
    private var fadeUpdates: AnyCancellable?

    var isBusy: Bool { status == .capturing || status == .thinking }
    var isBuildingDeck: Bool { deckStatus == .capturing || deckStatus == .thinking }
    /// The cards logged so far, one entry per copy.
    var pool: [String] { picks.map(\.taken) }
    /// Cards the current build read from the MTGO window that still aren't logged.
    var screenCards: [String] { deck?.unloggedScreenCards(picks: pool) ?? [] }

    func launch() {
        picks = DraftStorage.load()
        deck = DeckStorage.load()
        if !settings.setCode.isEmpty {
            Task { await ratings.load(set: settings.setCode, format: settings.format, force: false) }
        }
        // Fade only while there's nothing to read: not during an analysis, with picks up, or on an error.
        fadeUpdates = Publishers.CombineLatest4(settings.$fadePanel, settings.$hasAPIKey, $status, $analysis)
            .map { fade, hasKey, status, analysis in
                fade && hasKey && status == .idle && analysis == nil
            }
            .removeDuplicates()
            .sink { [windows] in windows.setPanelFaded($0) }
        showPanel()
        if !settings.hasAPIKey { showSettings() }
    }

    func showPanel() { windows.showPanel(self) }
    func togglePanels() { windows.togglePanels(self) }
    func showSettings() { windows.showSettings(self) }
    func showDeck() { windows.showDeck(self) }

    func analyzeFromUI() {
        showPanel()
        Task { await analyze() }
    }

    func analyze() async {
        guard !isBusy else { return }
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

    /// Shows the current build, or builds one if there isn't one yet and picks are logged.
    func openDeck() {
        if deck == nil && !picks.isEmpty {
            buildDeckFromUI()
        } else {
            showDeck()
        }
    }

    func buildDeckFromUI(request: String? = nil) {
        showDeck()
        Task { await buildDeck(request: request) }
    }

    /// Builds a 40-card deck from the logged picks, plus any pool cards visible in the MTGO window.
    /// With a request, revises the current build and keeps the cards it had read from the screen.
    func buildDeck(request: String? = nil) async {
        guard !isBuildingDeck else { return }
        guard let apiKey = settings.apiKey, !apiKey.isEmpty else {
            deckStatus = .error("Add your Anthropic API key in Settings.")
            showSettings()
            return
        }

        deckStatus = .capturing
        // The screenshot is optional: if it fails, build from the logged picks alone.
        var jpeg: Data?
        if ScreenCapturer.hasPermission(),
           let image = try? await ScreenCapturer.capture(target: settings.captureTarget) {
            jpeg = ImageEncoder.jpeg(from: image)
        }
        guard jpeg != nil || !picks.isEmpty else {
            deckStatus = .error("No picks logged, and the MTGO window couldn't be captured.")
            return
        }

        deckStatus = .thinking
        do {
            if !settings.setCode.isEmpty && !ratings.isLoaded(set: settings.setCode, format: settings.format) {
                await ratings.load(set: settings.setCode, format: settings.format, force: false)
            }
            let trimmed = request?.trimmingCharacters(in: .whitespacesAndNewlines)
            let isRevision = deck != nil && !(trimmed ?? "").isEmpty
            let carried = isRevision ? screenCards : []
            let builtFrom = picks.count
            let client = ClaudeClient(apiKey: apiKey, model: settings.model)
            var result = try await client.buildDeck(
                imageJPEG: jpeg,
                systemPrompt: Prompt.deckSystem,
                userText: Prompt.deckUserText(
                    pool: pool + carried,
                    rating: { [ratings] in ratings.rating(for: $0) },
                    previous: deck,
                    request: trimmed,
                    hasScreenshot: jpeg != nil
                )
            )
            result.builtFromPicks = builtFrom
            // Without a screenshot there was nothing to read.
            result.screenCards = carried + (jpeg == nil ? [] : result.screenCards)
            deck = result
            DeckStorage.save(result)
            deckStatus = .idle
        } catch {
            deckStatus = .error(error.localizedDescription)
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
        status = .idle
        deck = nil
        deckStatus = .idle
        DraftStorage.save(picks)
        DeckStorage.save(nil)
    }
}
