import AppKit
import Carbon.HIToolbox
import SwiftUI

@main
struct MagicMagicApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("MagicMagic", systemImage: "wand.and.stars") {
            MenuContent(settings: appDelegate.appState.settings)
                .environmentObject(appDelegate.appState)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var hotKey: HotKey?
    private var hideHotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitOlderCopies()
        let modifiers = UInt32(cmdKey | optionKey | controlKey)
        hideHotKey = HotKey(id: 2, keyCode: UInt32(kVK_ANSI_H), modifiers: modifiers) { [weak self] in
            self?.appState.togglePanels()
        }
        hotKey = HotKey(
            id: 1,
            keyCode: UInt32(kVK_ANSI_P),
            modifiers: modifiers
        ) { [weak self] in
            self?.appState.analyzeFromUI()
        }
        appState.launch()
        if hotKey == nil {
            appState.status = .error("Couldn't register \(AppState.hotKeyLabel). Use the Analyze button.")
        }
    }

    /// Two copies (say, one from Xcode and one macOS reopened) would both answer the hotkeys.
    private func quitOlderCopies() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        for copy in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        where copy != NSRunningApplication.current {
            copy.terminate()
        }
    }
}
