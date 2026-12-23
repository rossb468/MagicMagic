import AppKit
import SwiftUI

struct MenuContent: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        Button("Analyze Pack  \(AppState.hotKeyLabel)") { app.analyzeFromUI() }
            .disabled(app.isBusy)
        Button("Show Panel") { app.showPanel() }
        Button("Build Deck…") { app.buildDeckFromUI() }
            .disabled(app.isBusy || app.isBuildingDeck)
        Divider()
        Button("Undo Last Pick") { app.undoLastPick() }
            .disabled(app.picks.isEmpty)
        Button("New Draft") { app.newDraft() }
        Divider()
        Button("Settings…") { app.showSettings() }
        Button("Quit MagicMagic") { NSApp.terminate(nil) }
    }
}
