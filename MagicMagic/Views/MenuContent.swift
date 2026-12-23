import AppKit
import SwiftUI

struct MenuContent: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Button("Analyze Pack  \(AppState.hotKeyLabel)") { app.analyzeFromUI() }
            .disabled(app.isBusy)
        Button("Show Panel") { app.showPanel() }
        Button("Hide or Show Panels  \(AppState.hideHotKeyLabel)") { app.togglePanels() }
        Toggle("Fade Panel When Idle", isOn: $settings.fadePanel)
        Button("Build Deck…") { app.openDeck() }
        Divider()
        Button("Undo Last Pick") { app.undoLastPick() }
            .disabled(app.picks.isEmpty)
        Button("New Draft") { app.newDraft() }
        Divider()
        Button("Settings…") { app.showSettings() }
        Button("Quit MagicMagic") { NSApp.terminate(nil) }
    }
}
