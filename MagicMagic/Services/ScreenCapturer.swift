import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

/// Which window to capture, saved in settings. Matched by app, then by title.
struct CaptureTarget: Codable, Hashable {
    var bundleID: String?
    var appName: String
    var title: String

    var label: String {
        title.isEmpty || title == appName ? appName : "\(appName) — \(title)"
    }
}

struct WindowChoice: Identifiable, Hashable {
    let id: CGWindowID
    let target: CaptureTarget
}

enum ScreenCapturer {
    static func hasPermission() -> Bool { CGPreflightScreenCaptureAccess() }

    private static var hasAsked = false

    /// Shows the system prompt, at most once per launch: a grant only takes effect after a relaunch.
    @MainActor
    static func requestPermission() {
        guard !hasAsked else { return }
        hasAsked = true
        CGRequestScreenCaptureAccess()
    }

    @MainActor
    static func openPermissionSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Normal-sized windows from other apps, for the picker in Settings.
    static func availableWindows() async throws -> [WindowChoice] {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let ownBundle = Bundle.main.bundleIdentifier
        var seen = Set<CaptureTarget>()
        var choices: [WindowChoice] = []
        for window in content.windows {
            guard
                window.windowLayer == 0,
                window.frame.width >= 400,
                window.frame.height >= 300,
                let app = window.owningApplication,
                app.bundleIdentifier != ownBundle
            else { continue }
            let target = CaptureTarget(
                bundleID: app.bundleIdentifier,
                appName: app.applicationName,
                title: window.title ?? ""
            )
            guard seen.insert(target).inserted else { continue }
            choices.append(WindowChoice(id: window.windowID, target: target))
        }
        return choices.sorted {
            $0.target.label.localizedCaseInsensitiveCompare($1.target.label) == .orderedAscending
        }
    }

    /// Captures the chosen window, or the main display when no window is chosen.
    static func capture(target: CaptureTarget?) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)

        if let target {
            guard let window = bestWindow(for: target, in: content.windows) else {
                throw AppError("Couldn't find \(target.label). Make sure it's open and not minimized, or pick it again in Settings.")
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let config = configuration(for: filter)
            config.ignoreShadowsSingleWindow = true
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }

        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
            ?? content.displays.first
        else {
            throw AppError("No display available to capture.")
        }
        let ownApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration(for: filter))
    }

    private static func configuration(for filter: SCContentFilter) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.width = max(1, Int(filter.contentRect.width * scale))
        config.height = max(1, Int(filter.contentRect.height * scale))
        config.showsCursor = false
        return config
    }

    private static func bestWindow(for target: CaptureTarget, in windows: [SCWindow]) -> SCWindow? {
        let sameApp = windows.filter { window in
            guard window.windowLayer == 0, let app = window.owningApplication else { return false }
            if let bundleID = target.bundleID { return app.bundleIdentifier == bundleID }
            return app.applicationName == target.appName
        }
        if let exact = sameApp.first(where: { ($0.title ?? "") == target.title }) {
            return exact
        }
        // VM window titles can change; fall back to that app's largest window.
        return sameApp.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
}
