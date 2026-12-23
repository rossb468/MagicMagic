import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var ratings: RatingsStore

    @State private var apiKeyDraft = ""
    @State private var windows: [WindowChoice] = []
    @State private var windowError: String?

    var body: some View {
        Form {
            Section("Anthropic API") {
                SecureField(settings.hasAPIKey ? "Saved (enter a new key to replace)" : "sk-ant-…", text: $apiKeyDraft)
                HStack {
                    Button("Save Key") {
                        settings.saveAPIKey(apiKeyDraft)
                        apiKeyDraft = ""
                    }
                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text(settings.hasAPIKey ? "Key saved in Keychain" : "No key saved")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Picker("Model", selection: $settings.model) {
                    ForEach(SettingsStore.models, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
            }

            Section("17lands ratings") {
                TextField("Set code (e.g. TLA)", text: $settings.setCode)
                    .onSubmit(downloadRatings)
                Picker("Format", selection: $settings.format) {
                    ForEach(SettingsStore.formats) { format in
                        Text(format.name).tag(format.id)
                    }
                }
                HStack {
                    Button("Download Ratings", action: downloadRatings)
                        .disabled(settings.setCode.trimmingCharacters(in: .whitespaces).isEmpty)
                    Text(ratings.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Ratings come from MTG Arena drafts on 17lands. They're refreshed daily.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Capture") {
                Picker("Window", selection: $settings.captureTarget) {
                    Text("Entire main display").tag(CaptureTarget?.none)
                    ForEach(windows) { choice in
                        Text(choice.target.label).tag(Optional(choice.target))
                    }
                    if let current = settings.captureTarget,
                       !windows.contains(where: { $0.target == current }) {
                        Text("\(current.label) (not open)").tag(Optional(current))
                    }
                }
                HStack {
                    Button("Refresh Window List") {
                        Task { await loadWindows() }
                    }
                    if !ScreenCapturer.hasPermission() {
                        Button("Grant Screen Recording") {
                            ScreenCapturer.requestPermission()
                            ScreenCapturer.openPermissionSettings()
                        }
                    }
                }
                if let windowError {
                    Text(windowError).font(.caption).foregroundStyle(.red)
                }
                Text("Pick your VM's window. Hotkey: \(AppState.hotKeyLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 500)
        .task { await loadWindows() }
    }

    private func downloadRatings() {
        Task { await ratings.load(set: settings.setCode, format: settings.format, force: true) }
    }

    private func loadWindows() async {
        guard ScreenCapturer.hasPermission() else {
            windowError = "Screen Recording permission is needed to list windows. Grant it, then relaunch MagicMagic."
            return
        }
        do {
            windows = try await ScreenCapturer.availableWindows()
            windowError = nil
        } catch {
            windowError = error.localizedDescription
        }
    }
}
