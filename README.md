# MagicMagic

A macOS menu bar app that captures your Magic Online draft (running in a Windows VM) with a hotkey, sends it to Claude, and lists every viable pick, best first, in a floating panel.

## Setup

1. Install XcodeGen and generate the project:
   ```sh
   brew install xcodegen
   xcodegen
   open MagicMagic.xcodeproj
   ```
2. Build and run (⌘R). The app lives in the menu bar (wand icon), with no Dock icon.
3. In Settings:
   - Paste an Anthropic API key from console.anthropic.com. It's stored in the Keychain, never in this repo.
   - Enter the set code you're drafting (e.g. `TLA`) and download its 17lands ratings.
   - Pick your VM's window under **Capture**.
4. macOS will ask for **Screen Recording** permission on the first capture. Grant it in System Settings → Privacy & Security, then relaunch.

Rerun `xcodegen` after pulling changes that add or remove files.

## Using it

- With a pack on screen, press **⌃⌥⌘P** (or click **Analyze**).
- Click the card you took to log it. The draft history goes into the next request, so Claude knows your pool and what wheels.
- When the draft ends, open MTGO's deckbuilding screen and click **Build your deck** in the panel (or the stack icon, or **Build Deck…** in the menu). Claude builds a 40-card deck from your logged picks plus any pool cards it can see on screen that you didn't log (the deck panel lists those), with a mana curve, basics split and sideboard options. Type a change (for example "splash the red removal") and click **Rebuild** to revise it. **Copy List** copies it as text.
- Press **⌃⌥⌘H** (or click the eye) to hide the panels, and again to bring them back. Analyzing a pack also brings the pick panel back.
- Click the half-circle in the pick panel to fade it when it's idle. It goes mostly see-through until you point at it, and shows fully while it's thinking or has picks or an error to read.
- Use **New Draft** before each draft. It also clears the deck.

If the hotkey doesn't fire while the VM has focus, the VM is capturing the keystroke. Use the panel's Analyze button, or check your VM's keyboard settings so macOS shortcuts pass through.

## Signing note

The project is ad-hoc signed so it builds with no setup. The downside is that macOS treats every rebuild as a new app, so it asks again for Screen Recording and Keychain access, even when System Settings shows MagicMagic as enabled. To fix that, create `Local.xcconfig` next to `project.yml` (it's gitignored):

```
CODE_SIGN_STYLE = Automatic
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOURTEAMID
```

Then rebuild, clear the old permission with `tccutil reset ScreenCapture com.rossbower.MagicMagic`, and allow Screen Recording once more.

## Layout

- `App/`: app entry point, `AppState` (draft, analysis and deck flow), window management
- `Services/`: Claude API client, 17lands ratings, ScreenCaptureKit capture, hotkey, Keychain
- `Models/`: data types, prompt, settings
- `Views/`: floating pick panel, deck panel, settings, menu
