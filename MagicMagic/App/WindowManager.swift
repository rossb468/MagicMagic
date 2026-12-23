import AppKit
import SwiftUI

/// Owns the floating pick panel, the deck panel and the settings window.
@MainActor
final class WindowManager {
    private var panel: FadingPanel?
    private var deckPanel: FadingPanel?
    private var deckWasVisible = false
    private var panelFaded = false
    private var settingsWindow: NSWindow?

    func showPanel(_ app: AppState) {
        if panel == nil {
            panel = Self.floatingPanel(
                title: "MagicMagic",
                size: NSSize(width: 340, height: 460),
                autosaveName: "MagicMagicPanel",
                content: PanelView(settings: app.settings, ratings: app.ratings).environmentObject(app)
            )
            panel?.isFaded = panelFaded
        }
        panel?.orderFrontRegardless()
    }

    /// Fades the pick panel until the pointer is over it. The deck panel never fades.
    func setPanelFaded(_ faded: Bool) {
        panelFaded = faded
        panel?.isFaded = faded
    }

    /// Hides the pick and deck panels, or brings back what was showing.
    func togglePanels(_ app: AppState) {
        let deckVisible = deckPanel?.isVisible ?? false
        if panel?.isVisible ?? false || deckVisible {
            deckWasVisible = deckVisible
            panel?.orderOut(nil)
            deckPanel?.orderOut(nil)
        } else {
            showPanel(app)
            if deckWasVisible { showDeck(app) }
        }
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
    ) -> FadingPanel {
        let panel = FadingPanel(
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
        panel.trackHover()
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
