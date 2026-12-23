import AppKit
import SwiftUI

/// Owns the floating pick panel and the settings window.
@MainActor
final class WindowManager {
    private var panel: NSPanel?
    private var settingsWindow: NSWindow?
    private var deckWindow: NSWindow?

    func showPanel(_ app: AppState) {
        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 340, height: 460),
                styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.title = "MagicMagic"
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            // Stay visible over a full-screen VM and on every Space.
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(
                rootView: PanelView(ratings: app.ratings).environmentObject(app)
            )
            if !panel.setFrameUsingName("MagicMagicPanel") {
                panel.center()
            }
            panel.setFrameAutosaveName("MagicMagicPanel")
            self.panel = panel
        }
        panel?.orderFrontRegardless()
    }

    func showDeck(_ app: AppState) {
        if deckWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 620),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Deck"
            window.isReleasedWhenClosed = false
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = NSHostingView(rootView: DeckView().environmentObject(app))
            if !window.setFrameUsingName("MagicMagicDeck") {
                window.center()
            }
            window.setFrameAutosaveName("MagicMagicDeck")
            deckWindow = window
        }
        deckWindow?.orderFrontRegardless()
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
            window.contentView = NSHostingView(
                rootView: SettingsView(settings: app.settings, ratings: app.ratings)
            )
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
