import AppKit
import SwiftUI

/// Owns the floating pick panel, the deck panel and the settings window.
@MainActor
final class WindowManager {
    private var panel: NSPanel?
    private var deckPanel: NSPanel?
    private var settingsWindow: NSWindow?

    func showPanel(_ app: AppState) {
        if panel == nil {
            panel = Self.floatingPanel(
                title: "MagicMagic",
                size: NSSize(width: 340, height: 460),
                autosaveName: "MagicMagicPanel",
                content: PanelView(settings: app.settings, ratings: app.ratings).environmentObject(app)
            )
        }
        panel?.orderFrontRegardless()
    }

    func showDeck(_ app: AppState) {
        if deckPanel == nil {
            deckPanel = Self.floatingPanel(
                title: "MagicMagic Deck",
                size: NSSize(width: 380, height: 640),
                autosaveName: "MagicMagicDeck",
                content: DeckView(ratings: app.ratings).environmentObject(app)
            )
        }
        deckPanel?.orderFrontRegardless()
    }

    /// A non-activating panel that floats over a full-screen VM and on every Space.
    private static func floatingPanel(
        title: String,
        size: NSSize,
        autosaveName: String,
        content: some View
    ) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = title
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: content)
        if !panel.setFrameUsingName(autosaveName) {
            panel.center()
        }
        panel.setFrameAutosaveName(autosaveName)
        return panel
    }

    func showSettings(_ app: AppState) {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 560),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "MagicMagic Settings"
            window.isReleasedWhenClosed = false
            // Float and follow the user, so it isn't left behind Xcode or a full-screen VM.
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.contentView = NSHostingView(
                rootView: SettingsView(settings: app.settings, ratings: app.ratings)
            )
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        // macOS can refuse the activation above; show the window anyway.
        settingsWindow?.orderFrontRegardless()
    }
}
