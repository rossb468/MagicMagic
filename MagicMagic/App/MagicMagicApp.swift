import AppKit
import Carbon.HIToolbox
import SwiftUI

@main
struct MagicMagicApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("MagicMagic", systemImage: "wand.and.stars") {
            MenuContent()
                .environmentObject(appDelegate.appState)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey(
            keyCode: UInt32(kVK_ANSI_P),
            modifiers: UInt32(cmdKey | optionKey | controlKey)
        ) { [weak self] in
            self?.appState.analyzeFromUI()
        }
        appState.launch()
        if hotKey == nil {
            appState.status = .error("Couldn't register \(AppState.hotKeyLabel). Use the Analyze button.")
        }
    }
}
