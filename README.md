# NotchDeck

**Your MacBook's notch, turned into a control center.** Hover the notch and it opens into a panel with your
music, calendar, files, an AI chat, a system monitor, approvals for Claude Code and Codex, and more. Move the
pointer away and it tucks itself back into the camera housing.

NotchDeck is a native macOS app written in Swift (SwiftUI + AppKit). It lives in the menu bar, has no Dock
icon, and only uses CPU while a tab that needs it is open.

> **Status:** early (version 0.1.0). It's feature-complete and used daily, but there's no signed public release
> yet. To run it today you build it from source (below).

---

## Contents

- [Features](#features)
- [Requirements](#requirements)
- [Getting NotchDeck](#getting-notchdeck)
- [Using it](#using-it)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Permissions](#permissions)
- [Privacy](#privacy)
- [Good to know](#good-to-know)
- [Building and contributing](#building-and-contributing)
- [Project layout](#project-layout)
- [License](#license)

---

## Features

### The notch itself
- **Hover to open, move away to close.** Or click it, or press **⌃⌥N**. The hover open / close delays are
  adjustable.
- **Two themes:** Classic Black (blends into the hardware notch) and Frosted Glass.
- **Live activities while closed:** small "wings" beside the notch show album art and a visualizer while music
  plays, a countdown before your next meeting, a Pomodoro timer, battery and device pills, and a "Done" pulse
  when a coding agent finishes.
- **Synced lyrics** (optional): the current line appears under the closed notch, in time with the song.
- **Position:** keep it on the camera notch, or move it anywhere along the top of the screen.
- **Works on any Mac:** on displays without a notch it shows as a small pill at the top center.
- **Stays put** through Space switches and Mission Control.

### Modules (tabs)
Turn each one on or off and reorder them in Settings → Modules.

| Module | What it does |
|---|---|
| **Media** | Now Playing for Apple Music and Spotify: artwork with matching colors, play / pause / skip, scrubbing, a bars or wave visualizer, and output-device switching. |
| **File Tray** | Drop files, images, text or links onto the notch to keep them handy; drag them back out, AirDrop them or zip them. |
| **AI Chat** | Chat with Claude, Gemini or any OpenAI-compatible endpoint (local models included) using your own API keys. Streaming Markdown, code blocks, attachments (files, screenshots, the clipboard), history. Opens from anywhere with **⌥Space**. |
| **Agent Hooks** | Approve or deny **Claude Code** and **Codex** permission requests right from the notch, with the exact command, diff or file shown. Live progress of what the agent is doing (steps, "Thinking…", its latest message), three display styles, and the default permission mode for new sessions. |
| **System** | CPU (per core, efficiency / performance clusters), GPU, memory, swap, power and thermal state, with 2-minute trends. No admin rights or helper tools. |
| **Calendar** | Upcoming events with one-click **Join** for Zoom, Google Meet, Teams and Webex; optional month grid. |
| **Live Activities** | Battery details, connected Bluetooth devices with battery levels (AirPods left / right / case, Magic Keyboard, Mouse and Trackpad), and recent downloads you can drag straight into other apps. |
| **Pomodoro** | Focus / break timer with a countdown beside the notch. |
| **To-Dos** | A small checklist, saved locally. |
| **Stickies** | Notes for later in a swipeable carousel, saved locally. |
| **Clipboard** | Your recent copies (text, images, files); click one to copy it again. Kept in memory only. |
| **World Clock** | Analog clocks for the cities you pick. |
| **Usage** | Tokens and estimated cost for AI Chat, Claude Code and Codex, plan limits, and your configured MCP servers. |
| **Terminal** | A real terminal running your login shell, right in the notch. |
| **Mirror** | A quick camera preview. |

---

## Requirements

- **macOS 14 Sonoma or later.**
- **Apple silicon or Intel** (builds are universal).
- **Best on a MacBook with a notch.** Other displays get a pill-shaped notch at the top of the screen.
- To build: **Xcode 16 or later** (Swift 6). Dependencies come in through Swift Package Manager automatically.

---

## Getting NotchDeck

There's no notarized public download yet. Two ways to run it:

### Build it yourself (recommended)

```sh
git clone https://github.com/mingikang31/NotchDeck.git
cd NotchDeck
open NotchDeck.xcodeproj     # then press ⌘R in Xcode
```

Or from the command line:

```sh
xcodebuild -project NotchDeck.xcodeproj -scheme NotchDeck -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/NotchDeck.app
```

For everyday use, install an optimized build into `/Applications`:

```sh
./Scripts/install-local.sh
```

It builds a Release copy, quits any running NotchDeck, replaces `/Applications/NotchDeck.app` and opens it.
Your settings carry over between installs.

### A test build from the author

Testers may receive a zip made with `Scripts/package-for-testers.sh`. Because it isn't notarized yet, macOS
blocks it the first time:

1. Drag **NotchDeck.app** into Applications and open it. macOS says it can't verify the app; click **Done**.
2. Open **System Settings → Privacy & Security**, find "NotchDeck was blocked", click **Open Anyway** and enter
   your password.

If that button doesn't appear, run this once in Terminal, then open NotchDeck again:

```sh
xattr -dr com.apple.quarantine /Applications/NotchDeck.app
```

### Trial and license

NotchDeck is planned as a paid app with a **7-day free trial**. License activation is built in, but the
license server isn't live yet.

---

## Using it

- **Find it:** NotchDeck has no Dock icon. Look for its icon in the menu bar, or just hover the notch.
- **Open / close:** hover the notch (or click it, or press **⌃⌥N**); move the pointer away, click outside or press
  ⌃⌥N again to close. A notch opened by a shortcut stays open until you close it.
- **Settings:** the gear in the open notch, the menu bar icon, or right-click the notch.
- **Quit:** right-click the notch → *Quit NotchDeck* (handy when the menu bar is too full to show the icon).
- **Switch tabs** with the icons across the top of the open notch.

### Setting up the parts that need it

| Feature | Setup |
|---|---|
| **AI Chat** | Settings → AI & Agents → API Keys: add a Claude (Anthropic), Gemini or custom endpoint key. |
| **Claude Code / Codex approvals** | Settings → AI & Agents → **Install Claude Code Hook** and / or **Install Codex Hook**. For Codex, run `/hooks` in Codex once and trust the NotchDeck hooks. Takes effect in new agent sessions. |
| **Live Claude plan limits** | Settings → AI & Agents → Usage: turn on *Live plan usage from your Claude sign-in* (macOS asks once whether NotchDeck may read Claude Code's sign-in from your keychain). |
| **Calendar** | Open the Calendar tab → *Connect Calendar*. Pick which calendars show in Settings → Modules. |
| **Media** | Allow NotchDeck to control Music / Spotify when macOS asks. |
| **Clipboard history** | System Settings → Privacy & Security → **Paste from Other Apps** → allow NotchDeck. |
| **Lyrics** | Media tab → speech-bubble button, or Settings → Modules → Media. Off by default. |

### Coding agent approvals, in short

Once a hook is installed, whenever Claude Code or Codex would ask permission (run a command, edit a file, use an
MCP tool), the notch opens with a card showing exactly what it wants to do.

- **Allow** with ⌘↩, **Deny** with Esc, or **Always** with ⌘⇧↩ (when the agent offers a "don't ask again" rule).
  While a card is on screen these keys work from any app.
- The card stays until you answer. If you answer in the terminal or VS Code instead, it closes by itself.
- Unanswered after 2 minutes, the request goes back to the agent's own prompt.
- NotchDeck never approves anything on its own. If it isn't running, the agents ask as usual.

---

## Keyboard shortcuts

Change them in Settings → Shortcuts.

| Action | Default |
|---|---|
| Open / close the notch | ⌃⌥N |
| Open / close AI Chat | ⌥Space |
| Approve / deny / always allow an agent request (while its card shows) | ⌘↩ / Esc / ⌘⇧↩ |
| Play / pause media, open File Tray, start / pause Pomodoro, camera Mirror, approve pending agent request | not set; record your own |

---

## Permissions

NotchDeck asks only when a feature needs something:

| Permission | Used for |
|---|---|
| Automation (Music, Spotify) | Now Playing and playback controls |
| Calendars | The Calendar tab and meeting countdowns |
| Bluetooth | Device connection pills and battery levels |
| Downloads folder | The recent-downloads list |
| Camera | The Mirror tab (only while it's open) |
| Screen Recording | Attaching a screen selection in AI Chat |
| Paste from Other Apps | Clipboard history |
| Accessibility (optional) | Closing the notch when Mission Control opens |

**Permissions last only while NotchDeck runs by default.** NotchDeck resets its own approvals when it opens and
quits, so expect prompts again at each launch. To have macOS remember them normally, turn off *Ask for
permissions every time NotchDeck opens* in Settings → General.

---

## Privacy

- **Everything stays on your Mac** except what a feature you use has to send:
  - **AI Chat** sends your messages to the provider whose key you entered (Anthropic, Google or your own endpoint).
  - **Lyrics** (off by default) send the playing track's title, artist, album and length to [lrclib.net](https://lrclib.net).
  - **Live Claude plan limits** (off by default) ask Anthropic for your usage with Claude Code's own sign-in.
  - **License activation** talks to NotchDeck's license server.
  - **Update checks** (once public releases exist) ask NotchDeck's update feed for new versions.
- **API keys** live in your macOS Keychain, never in files or preferences.
- **Agent hooks** talk to NotchDeck over `127.0.0.1` only, protected by a per-install token.
- **Usage numbers** come from Claude Code's and Codex's local logs; only the usage fields are read.
- **Clipboard history** is kept in memory and never written to disk.
- **No analytics or tracking.**

---

## Good to know

- **Builds you make yourself are ad-hoc signed.** After each rebuild, macOS may ask again for Keychain access
  (choose **Always Allow**) and for permissions, because it sees a new app each time.
- **Release builds made locally need the hardened runtime off** (`install-local.sh` does this); otherwise macOS
  refuses to load the bundled Sparkle framework. Public releases will be Developer ID-signed and notarized instead.
- **Agent hook changes apply to new sessions** of Claude Code / Codex, and to every session on the Mac
  (VS Code's Claude Code extension included).
- **Claude Code / Codex costs in the Usage tab are estimates** at API list prices. AI Chat costs are real.
- **"Keep the notch on screen while switching Spaces"** uses an undocumented macOS window API, as other notch apps do.
  If a future macOS changes it, NotchDeck falls back to the normal behavior; you can also turn it off in
  Settings → General → Displays.
- **Mission Control detection needs Accessibility permission**; switching Spaces doesn't.
- **Not built yet:** Reminders, media from browsers / system audio, dragging several tray items out at once.

---

## Building and contributing

```sh
# Build (Debug)
xcodebuild -project NotchDeck.xcodeproj -scheme NotchDeck -derivedDataPath build/DerivedData build

# Run the tests (Swift Testing)
xcodebuild -project NotchDeck.xcodeproj -scheme NotchDeck -derivedDataPath build/DerivedData test
```

- In Xcode: ⌘R to run, ⌘U to test. New `.swift` files in `NotchDeck/` or `NotchDeckTests/` are picked up
  automatically (synchronized folders), so no project edits are needed.
- Tests never show a notch on screen and never touch your real Claude Code / Codex configs.
- Dependencies (Swift Package Manager): [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts),
  [Sparkle](https://github.com/sparkle-project/Sparkle), and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)
  (pinned to 1.10.1; later versions add a build plugin).
- Useful launch flags (pass after `--args` with `open`, or in the Xcode scheme): `-notchdeck.debug.startExpanded YES`
  opens the notch at launch; `-notchdeck.debug.showsGeometryOutline YES` outlines the detected notch.
- Logs: `log show --last 5m --predicate 'subsystem == "com.notchdeck.NotchDeck"'`.
- The app icon is drawn in code: edit `Scripts/make-app-icon.swift`, run `swift Scripts/make-app-icon.swift`, and
  rebuild. It writes every size into `NotchDeck/Assets.xcassets/AppIcon.appiconset`.
- The license server (a Cloudflare Worker with a local dev server) is in
  [`Server/license-proxy`](Server/license-proxy/README.md). Secrets go in a git-ignored `.env`; see `.env.example`.

---

## Project layout

```
NotchDeck/
  App/                 entry point, menu bar, dependency container
  Core/Windowing/      the notch window, geometry, hover / collapse state machine
  Core/Theme/          Classic Black and Frosted Glass
  Core/Licensing/      trial, license activation, offline receipts
  Core/Persistence/    settings, API keys
  Core/Shortcuts/      global shortcuts
  Modules/             one folder per tab (Media, File Tray, AI Chat, Agent Hooks, System, Calendar, …)
  UI/                  shared views and the Settings window
NotchDeckTests/        unit tests
Config/                build settings, Info.plist, entitlements
Server/license-proxy/  license server (Cloudflare Worker)
Scripts/               install-local.sh, package-for-testers.sh, make-app-icon.swift, license-keygen.swift
```

---

## License

No open-source license has been chosen for this project yet, so all rights are reserved by the author.
Please open an issue before reusing the code.
