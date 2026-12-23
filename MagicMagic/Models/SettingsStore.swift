import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    static let models = ["claude-sonnet-5-5", "claude-opus-5-5", "claude-haiku-5-5"]
    struct DraftFormat: Identifiable, Hashable {
        let id: String
        let name: String
    }

    static let formats: [DraftFormat] = [
        DraftFormat(id: "PremierDraft", name: "Premier Draft"),
        DraftFormat(id: "TradDraft", name: "Traditional Draft"),
        DraftFormat(id: "QuickDraft", name: "Quick Draft"),
    ]

    private enum Keys {
        static let model = "model"
        static let setCode = "setCode"
        static let format = "format"
        static let captureTarget = "captureTarget"
        static let fadePanel = "fadePanel"
    }

    private static let apiKeyAccount = "anthropic-api-key"
    private let defaults = UserDefaults.standard

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var setCode: String {
        didSet { defaults.set(setCode, forKey: Keys.setCode) }
    }

    @Published var format: String {
        didSet { defaults.set(format, forKey: Keys.format) }
    }

    @Published var captureTarget: CaptureTarget? {
        didSet {
            if let captureTarget, let data = try? JSONEncoder().encode(captureTarget) {
                defaults.set(data, forKey: Keys.captureTarget)
            } else {
                defaults.removeObject(forKey: Keys.captureTarget)
            }
        }
    }

    /// Make the pick panel mostly see-through when there's nothing to read on it.
    @Published var fadePanel: Bool {
        didSet { defaults.set(fadePanel, forKey: Keys.fadePanel) }
    }

    @Published private(set) var hasAPIKey: Bool

    init() {
        let d = UserDefaults.standard
        model = d.string(forKey: Keys.model) ?? Self.models[0]
        setCode = d.string(forKey: Keys.setCode) ?? ""
        format = d.string(forKey: Keys.format) ?? "PremierDraft"
        if let data = d.data(forKey: Keys.captureTarget) {
            captureTarget = try? JSONDecoder().decode(CaptureTarget.self, from: data)
        } else {
            captureTarget = nil
        }
        fadePanel = d.bool(forKey: Keys.fadePanel)
        hasAPIKey = !(Keychain.read(account: Self.apiKeyAccount) ?? "").isEmpty
    }

    var apiKey: String? { Keychain.read(account: Self.apiKeyAccount) }

    func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.save(trimmed, account: Self.apiKeyAccount)
        hasAPIKey = !trimmed.isEmpty
    }
}
