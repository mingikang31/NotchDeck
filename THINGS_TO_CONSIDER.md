# NotchDeck — Things to Consider

The running notebook for this project: what exists, how to work it, what to watch out for, and
what's next. Kept up to date as each phase lands. The full product spec is
[`notchdeck_technical_specification.txt`](notchdeck_technical_specification.txt).

_Last updated: 2026-11-28. All seven phases are built; the 2026-11-28 round fixed / added everything in the user's
`bugs_to_fix.md` (see §0 and the log). Next: the user checks this round by hand, then distribution or more features.
Start with §0._

---

## 0. Start here (handoff for the next session)

**State of the project**
- All roadmap phases (1–6) plus post-spec Phase 7 are built, tested and committed on `main`. **290 tests**,
  all passing (`xcodebuild … test`, ~18 s).
- **2026-11-28 round (from the user's `bugs_to_fix.md`, untracked file in the repo root):** all six items built,
  **not committed yet** (the user checks by hand first):
  1. Space switches / Mission Control close the open notch, which then waits for a fresh hover (no re-open
     glitch). Mission Control needs Accessibility (Settings → General → Behavior → *Mission Control*).
  2. A waiting agent request keeps the notch open until answered; ⌘↩ / ⌘⇧↩ work from any app while the card
     is on screen; permission modes for new sessions (Claude: Manual / Edit automatically / Plan / Auto;
     Codex: Ask for approval / Approve for me / Full access) + "Allow, then switch this session to…".
  3. Agents tab shows live progress / conversation (Progress, Conversation, Compact styles), Notchnook-like.
  4. New **Stickies** module (carousel, saved notes).
  5. Calendar: optional *List + month calendar* layout (the old list stays the default).
  6. Usage: logs re-read only when the Usage tab is clicked (no polling); live Claude plan % kept across
     relaunches; the status line was connected for the user (see log 2026-11-28).
  Follow-ups the same day: dropdowns (permission modes, audio output) no longer close the notch; Calendar month
  layout got a Today button and "SAT NOV 28" (no week number); key hints under Deny / Always / Allow; requests
  answered in VS Code's own dialog now close the card; stale Claude plan numbers are labeled "last known".
  Then (user-approved): **live Claude plan % from Claude Code's sign-in** (keychain → Anthropic's usage endpoint),
  turned on for the user; and the collapse after answering a card by keyboard was smoothed (the card no longer
  takes keyboard focus; Esc / ⌘↩ / ⌘⇧↩ are system-wide while it shows). The user pushes to GitHub (`origin/main`) themselves; at the pause
  it was in sync through commit `d1facbb`. Don't push unless the user asks.
- The user runs NotchDeck day to day on this Mac. For personal use, `./Scripts/install-local.sh` builds an
  optimized copy and installs it in `/Applications` (§2).
- **Public distribution is not set up yet**, and is the user's next big decision. The full plan is in
  `distribution.md`, and business / tax notes for California are in `business-and-taxes.md`. **Both are local
  only** (git-ignored, never committed: the user doesn't want them on the public GitHub page). Read them before
  any distribution work.

**Before public release, these are blocking** (details in `distribution.md`)
1. **Apple Developer Program + Developer ID signing + notarization.** Ad-hoc builds re-prompt for Keychain and
   permissions on every rebuild, and an ad-hoc **Release** build doesn't launch at all (Sparkle fails library
   validation, §4 "Release builds and library validation").
2. **LemonSqueezy is shutting down** (sign-ups closed 2026-11-16, payments stop 2027-03-31). The user chose
   **Stripe one-time payments** (Managed Payments as merchant of record). Stripe doesn't issue license keys, so
   `Server/license-proxy/worker.js` needs a **Stripe mode** (webhook → create key in Cloudflare D1 → email it →
   thanks-page lookup → activation limit → revoke on refund) replacing the LemonSqueezy mode. Specified in
   `distribution.md` Part 4; not implemented yet. Alternatives with built-in keys (Polar, Dodo Payments,
   Creem, FastSpring) are compared there too.
3. Placeholders in `Config/NotchDeck.xcconfig` (`notchdeck.example` URLs, empty Release `LICENSE_PUBLIC_KEY`,
   empty Sparkle feed / key), no app icon (no asset catalog), bundle ID decision, version numbers.
4. Decide the default for "Ask for permissions every time NotchDeck opens" (ON now, the user's own preference;
   suggested OFF for customers).

**How the user likes to work** (also in Claude's memory)
- Keep this file updated with every change (status, how-to, gotchas, log). It's the project's notebook.
- **No alarming Keychain prompts:** secrets live in one cached vault item; never add per-use Keychain reads.
- Secrets (master key, signing keys) only in the git-ignored `.env` / Cloudflare secrets; never print or commit.
- Commit when asked (they often say "commit" after checking things work). Don't push unless asked.
- They check changes by hand and report what they see; give clear "what to try" notes. They use Spotify,
  Bluetooth headphones ("gusher 3.0"), Claude Code daily, Frosted Glass theme, Graphite / chosen accents.
- They prefer measured fixes (root cause + evidence) over guesses, and want CPU / memory kept minimal.

**Open items not yet confirmed by the user**
- Everything from the 2026-11-28 round (§8 lists what to try). In particular: Mission Control closing the notch
  (after allowing Accessibility for the rebuilt app), ⌘↩ from the terminal while a card shows, Progress view with a
  real Claude Code session, Codex activity (Codex asks to trust the new hooks once: `/hooks`), Stickies scrolling
  with trackpad and mouse, month grid, Usage refresh-on-click.
- Terminal: typing across several commands (focus restoration fix), New Session button, look.
- Camera light turning off immediately when leaving Mirror.
- Bluetooth connection pill (after the AirPods crash fix) and battery levels.
- Live Claude Code plan usage: the status line is now connected; check the Usage tab shows the real session /
  weekly % after the next Claude Code reply.
- API key row layout (name left, hint inside the field), System Monitor color picker.
- Background "pulse" on the System tab (likely fixed by not re-setting the glass material; not seen on screen).

---

## 1. Roadmap status

| Phase | Scope | Status |
|---|---|---|
| 1 | Window shell: NotchPanel, NotchGeometry, hover/click animations, Classic Black + Frosted Glass | ✅ Done |
| 2 | SettingsStore, 6-tab Settings, global shortcuts, 7-day trial + license activation, Sparkle wiring | ✅ Done |
| 3 | Now Playing + visualizer, File Tray (drag in/out, AirDrop, zip), Calendar banner + meeting links | ✅ Done (confirmed) |
| 4 | Embedded AI Chat (Claude + Gemini streaming, Markdown, attachments, focus shortcut) | ✅ Done (Claude chat confirmed) |
| 5 | Claude Code & Codex agent hooks (127.0.0.1 server, hook installer, Approve/Deny card) | ✅ Done (Claude Code confirmed; Codex believed working) |
| 6 | Live Activities (battery, Bluetooth, Downloads), Pomodoro, To-Dos, Clipboard, Camera Mirror | ✅ Done (initial review OK; tweaks to come) |
| 7 | Post-spec: World Clock, Usage / token-cost tracker (AI Chat + Claude Code + Codex, MCP servers, plan limits), Terminal, synced lyrics | ✅ Built; lyrics, visualizer accent, usage settings confirmed; rest in §0 open items |
| R | Public release: Developer ID, notarization, Stripe licensing, Sparkle feed, website | ⏸ Planned (`distribution.md`, local only) |
| ✗ | Menu bar overflow drawer | Not built: macOS 27 already has it (see §4) |
| + | System Monitor tab (CPU / GPU / memory, asitop/macmon-style), requested 2026-11-26 | ✅ Done (styles approved) |
| B | 2026-11-28 round (`bugs_to_fix.md`): Spaces / Mission Control collapse, approval priority + modes, live agent Progress / Conversation views, Stickies, month calendar, on-demand Usage | ✅ Built, awaiting the user's check |

---

## 2. How to work the app

### Build, run, test

```sh
# Build (Debug)
xcodebuild -project NotchDeck.xcodeproj -scheme NotchDeck -derivedDataPath build/DerivedData build

# Run
open build/DerivedData/Build/Products/Debug/NotchDeck.app

# Unit tests
xcodebuild -project NotchDeck.xcodeproj -scheme NotchDeck -derivedDataPath build/DerivedData test
```

**For everyday personal use**, install an optimized build in `/Applications`:

```sh
./Scripts/install-local.sh
```

**License in the personal build:** it trusts the DEV public key and talks to the local DEV license server
(`http://127.0.0.1:8787`), like Debug builds, so the master-key activation shows "Master (unlimited)". To
(re)activate: `node Server/license-proxy/dev-server.mjs`, then Settings → License → master key (from `.env`). After
that it works offline; the server isn't needed. (Before 2026-11-27 the personal build had no license key, so it
silently fell back to the trial.)

It builds Release with the hardened runtime off (into `build/PerfRelease/`; an ad-hoc Release build with the
hardened runtime won't launch, see §4), quits the running copy, replaces `/Applications/NotchDeck.app` and
opens it. Each install may re-ask for Keychain access and permissions (ad-hoc signing); settings, the license
and API keys carry over. Debug builds use about 2× the CPU of Release.

**To let friends try it** (no building on their side):

```sh
./Scripts/package-for-testers.sh                  # 90-day trial
./Scripts/package-for-testers.sh --trial-days 30
```

Builds a universal (Apple silicon + Intel) Release with a longer trial (`TRIAL_DAYS` build setting → `NDTrialDays`;
normal builds stay 7 days), verifies architectures / signature / trial length, and zips it with `ditto` (plain
`zip` can break Sparkle's symlinks) together with a "How to open NotchDeck.txt" note for the testers. Output:
`TestTrial/NotchDeck-<version>-<N>day-trial.zip` (`TestTrial/` is git-ignored). Testers have to allow the
ad-hoc app once (System Settings → Privacy & Security → Open Anyway, or `xattr -dr com.apple.quarantine`).
License activation isn't configured in these builds (no license server yet), so the long trial is what gives
testers time. Don't hand out the master key for this: approvals are offline and can't be taken back.

Or open `NotchDeck.xcodeproj` in Xcode and press ⌘R / ⌘U. New `.swift` files dropped into
`NotchDeck/` or `NotchDeckTests/` are picked up automatically (synchronized folders); no project edits needed.

### Using it

- **No Dock icon.** NotchDeck is a menu bar agent app (`LSUIElement`). Look for the ▭ icon in the menu bar.
- **Open the notch:** hover the notch (it swells after ~150 ms, then opens), click it, or press **⌃⌥N**.
- **Close it:** move the pointer away (default), click outside, or press ⌃⌥N again. Escape only works
  once a text field in the notch has focus.
  - **Hover close delay** (Settings → General → Behavior, 0–500 ms like the open delay, default 200 ms): how long the pointer can
    be outside the open notch before it closes; coming back within that time keeps it open. Greyed out when
    *Collapse automatically* is "When clicking outside". (The hover *open* delay, 0–500 ms, default 150 ms,
    sits right above it.)
  - **When pointer-exit doesn't close it (on purpose):** opened by a *shortcut* (⌃⌥N, Open AI Chat, Open File
    Tray, Toggle Camera Mirror) or an approval card. It stays until you press the shortcut again or click
    outside. A *module* shortcut's hold ends as soon as you click a different tab; ⌃⌥N's hold covers every tab.
  - **A waiting agent request holds it open** (2026-11-28): clicks elsewhere, the pointer leaving, Space switches,
    Mission Control and display changes don't close it until you answer (Esc denies; ⌃⌥N still closes it; the
    ⋯ menu has "Answer in the terminal instead"). If its display disappears it reopens on another one.
  - **Space switches / Mission Control (changed 2026-12-05):** if your pointer is on the open notch, it **stays
    open** (it's on every Space); the 2026-11-28 version closed it ~1 s after the swipe, which looked buggy.
    If the pointer is elsewhere (a shortcut-opened notch), it closes and waits for a fresh hover, so it doesn't
    spring back open under a pointer that ends up on it. Hovering the top
    edge during Mission Control does nothing. Space switches need no permission; Mission Control needs
    Accessibility (Settings → General → Behavior → *Mission Control* → Allow Accessibility…), because macOS only
    announces it to apps with that permission (the Dock's `AXExposeShowAllWindows` / `…Exit` notifications).
  - It also stays open while a text field holds **unsent text** (a chat draft, a to-do being typed). Once the
    field is empty (sent / cleared), moving away closes it again.
- **Shortcut hints follow your settings:** the chat's "… opens this chat from anywhere" names whatever key
  you recorded in Settings → Shortcuts (or says to set one), and updates immediately when you change it.
- **Quit / reopen:** right-click the notch → *Quit NotchDeck*, or Settings → General → *Quit NotchDeck*,
  or the menu bar icon → *Quit NotchDeck*. **The menu bar icon can be invisible:** when the menu bar has
  more icons than fit, macOS hides the overflow behind the notch. That's why Quit also lives on the notch
  and in Settings. Reopen with
  `open build/DerivedData/Build/Products/Debug/NotchDeck.app`, by double-clicking that app in Finder, or ⌘R in Xcode.
  Add `--args -notchdeck.debug.ephemeralSecureStore YES` to skip the Keychain prompt on rebuilt Debug builds.
- **Settings:** menu bar icon → Settings… (⌘,), or the gear in the expanded notch. If you hide the
  menu bar icon, open NotchDeck again from Finder/Spotlight to get Settings back.
- **Themes:** switch Classic Black / Frosted Glass live from the notch header, the menu, or Settings → Appearance.
- **Alignment check:** menu → *Show Geometry Outline* draws a 1 pt red line that should trace the physical notch edge.
- **Module tabs:** the icons across the top of the expanded notch switch modules. Order and on/off live in
  Settings → Modules. Modules from later phases show a "coming in Phase N" card.
- **Live activities (collapsed):** while music plays, the collapsed notch grows small "wings": album art on
  the left, visualizer on the right. A meeting within 15 minutes takes over with a countdown ("In 12m")
  and title. Priority: ongoing/imminent meeting (≤15 min, and the first 10 min of an ongoing one) →
  playing music → meeting within the hour.
- **Media:** play/pause/next/previous, drag the bar to scrub, speaker icon to switch the Mac's output device.
  Works with **Music** and **Spotify**. The first time, macOS asks to let NotchDeck control each player: click Allow.
- **File Tray:** drag files, images or text **anywhere onto the notch** (collapsed or open). It opens into the
  tray and shows "Release to add". Drag items back out to Finder/Slack/Mail; double-click opens; click selects; actions
  (AirDrop / Zip / Clear) apply to the selection, or everything if nothing is selected.
- **AI Chat:** press **⌥Space** anywhere: the notch opens tall with the cursor in the message field (your
  current app stays in front). Or click the ✨ tab. First add a key: Settings → AI & Agents → API Keys.
  - **Model pill** (top-left): every model your keys can use, fetched live from each provider (Claude Models
    API, Gemini model list, custom endpoint `/models`), grouped by provider. Default: Claude Opus 5.5.
    Your pick becomes the default for new chats. *Refresh Model Lists* is at the bottom of the menu.
  - **Other model IDs:** Settings → AI & Agents → Models → pick the provider, type the ID, **Add**.
  - **Shortcut:** ⌥Space by default; change it in Settings → AI & Agents (or Shortcuts). Pressing it again
    while the chat is open tucks it back into the notch.
  - **Return** sends, **Shift-Return** adds a line. **Esc** or clicking outside closes the notch (typing keeps
    it open even if the pointer leaves).
  - **Attach** (📎): capture a screen selection, paste from clipboard, choose files, or pick items from the
    File Tray. **⌘V** in the message field attaches copied images/files. Dropping files on the open chat
    attaches them.
  - Replies stream with Markdown, syntax-highlighted code (**Copy Code**), **Copy Response** on hover, a
    collapsible "Thought process" summary, **Retry** on errors, **History** (🕘) and **New Chat** (✎).
- **Claude Code & Codex approvals (Agent Hooks):** Settings → AI & Agents → **Install Claude Code Hook**
  and/or **Install Codex Hook** (once each). **Codex extra step:** open Codex, run `/hooks`, and trust both
  NotchDeck hooks (Codex skips new or changed hooks until you do; repeat after an *Update Hook*).
  From then on, in **new** sessions, whenever the agent would ask permission (run a command,
  edit or write a file, use an MCP tool…), the notch opens with an approval card showing the exact command,
  a red/green diff, or the file content:
  - **Approve** (⌘↩), **Deny** (Esc), or **Always Allow** (⌘⇧↩, when Claude Code offers a "don't ask again"
    rule). The keys work as soon as the card appears, with no click needed.
  - Several requests queue up ("+2 waiting"). If you close the notch, the collapsed pill says **Approve?**;
    hover or click it to get the card back.
  - Not answered within **2 minutes** → handed back; Claude Code asks in the terminal as usual.
  - Answering in the terminal instead also works; the card disappears.
  - When Claude Code finishes a task: a **chime** and a green **Done · project** pulse beside the notch
    (chime can be turned off).
  - **Send Test Request** (per agent, same Settings section) shows a sample card through the real server; nothing runs.
  - Shortcut **Approve Pending Agent Request** (Settings → Shortcuts) approves without touching the mouse.
- **System (CPU / GPU / memory):** the **System** tab (chip icon). Live, once per second while it's open:
  - **CPU** % with efficiency- and performance-cluster frequencies, and a bar per core grouped by cluster;
  - **GPU** % with frequency and watts; **Memory** used / total, swap;
  - a 2-minute trend for each; power (CPU / GPU / Neural Engine); memory-pressure and thermal status.
  No admin password, no helper. It samples only while the tab is visible, so it costs nothing otherwise.
  - **Refresh rate:** 250 ms / 500 ms / 1 s (default) / 2 s / 5 s, in **Settings → Modules → System Monitor**
    only (it was taken off the notch to reduce clutter). Applies immediately. The sparklines always span the last 2 minutes (samples are
    placed by time, so changing the rate mid-way doesn't distort them).
  - **CPU / GPU / memory style** (same settings group): *Cards* (the original tiles with sparklines),
    *Meter rows* (one aligned row each: meter, value, details, mini trend), *Area graphs* (tiles with a filled
    2-minute graph), *Minimal* (big numbers and slim meters, no boxes). Only those three top components change;
    the per-core bars and the power/status row are the same in every style.
  - **The notch fits the tab exactly:** no empty space below the last row, whichever style is picked.
- **Calendar:** open the Calendar tab and click *Connect Calendar* (macOS asks for access). Shows upcoming
  events grouped by day (Today / Tomorrow / …). With more than three, **scroll** (trackpad/wheel) through them;
  a fade at the bottom and "scroll for more" in the header show there's more. Green **Join** button for Zoom, Google Meet,
  Teams and Webex links. The ↻ button re-syncs now; the sliders button opens the calendar settings.
- **Choosing calendars:** Settings → Modules → Calendar → *Choose Calendars…* (grouped by account). Same place:
  range (next 24 h / 3 days / 7 days, default 3 days) and *Include all-day events* (default on).
- **Live Activities** (bolt tab): battery card (percent, charging state, time left / to full, live watts in or
  out, adapter rating, health and cycle count), connected Bluetooth devices with battery levels (AirPods L / R /
  case, Magic Keyboard / Mouse / Trackpad), and the last downloads.
  - **Pills beside the notch** for a few seconds: plugged in / unplugged / charged, low battery at 20 %, 10 %
    and 5 %, a device connecting (with its battery), a new download. Hover or click the notch while one shows
    and it opens on the matching tab.
  - **Downloads:** each row can be dragged straight into any app, AirDropped, added to the File Tray, or shown
    in Finder; double-click opens it. Only files that *finished* downloading count (browser temp names like
    `.crdownload` / `.download` / `.part` are ignored until they're renamed).
  - Turn each one on or off in Settings → Modules → Live Activities. The tab's height fits its content.
- **Pomodoro** (timer tab): ring countdown, Start / Pause / Resume, Skip, Reset, sessions today, dots for the
  cycle. While it runs (or is paused) the countdown sits beside the notch; urgent meetings and agent requests
  still take priority over it, and it takes priority over music. When a phase ends: a chime and a pill.
  Durations (focus 25, break 5, long break 15 min, long break every 4) and auto-start in Settings → Modules →
  Pomodoro. Shortcut: *Start / Pause Pomodoro* (record one in Settings → Shortcuts). A running timer survives
  a relaunch.
- **To-Dos** (checklist tab): type and press Return to add; click the circle to tick; double-click a title to
  edit (empty title deletes); hover → ✕ to delete; *Clear Done*. Finished items sink to the bottom. Saved to
  `~/Library/Application Support/NotchDeck/todos.json`.
- **Clipboard** (clipboard tab): the last 25 clips (text, images, copied files). Click one to put it back on
  the clipboard, then ⌘V. Memory only, never written to disk, cleared when NotchDeck quits. Password-manager
  copies are skipped. **Needs one macOS setting** to record by itself (see §4 Clipboard).
- **World Clock** (globe tab): an analog face per city (light by day, dark by night), "Today, +3HRS" style offset
  and the digital time; right-click a clock to move or remove it. Add cities in Settings → Modules → World
  Clock (search: "seoul", "san fran", …). Defaults: here, New York, London, Tokyo.
- **Usage** (chart tab): Today / 7 days / 30 days. Cards per source (AI Chat, Claude Code, Codex) with cost,
  tokens and in / cache / out split; a by-model breakdown; plan limits (Codex plan % and reset; Claude Code
  only when a limit is close or hit); configured MCP servers (green dot = used in the active session).
  The **Agent Hooks** tab shows a one-line version under the approval queue (active session tokens and cost,
  MCP servers used, today's totals).
  - **Plan limits — Claude Code.** Live source: **Settings → AI & Agents → Usage → Live Claude Code plan
    usage → Connect.** Claude Code passes its status line command a JSON snapshot after every reply, and for
    Pro / Max / Ultra it includes `rate_limits.five_hour` / `seven_day` (`used_percentage` 0–100, `resets_at`
    epoch s); hooks don't get this. Connect installs `~/Library/Application Support/NotchDeck/claude-statusline.sh`
    (0700, holds the local token) as `statusLine` in `~/.claude/settings.json` (backed up first). It forwards the
    snapshot to `POST 127.0.0.1:<port>/notchdeck/statusline` in the background and prints
    "Session 85% · Week 38%" (or runs and prints your previous status line, which Disconnect restores).
    Needs the Agent Hooks module on (its server). Claude Code may need a new session to pick it up.
  - Without Connect, the fallback is `~/.claude.json` → `cachedUsageUtilization`, a copy Claude Code saves only
    now and then. **That's why the first version showed 19 % when the real numbers were ~85 % / ~38 %**: the
    copy was ~9 hours old. The tab says which source it's showing; live data is never replaced by an older copy.
  - **Customize** in Settings → AI & Agents → Usage: which sources (AI Chat / Claude Code / Codex), which
    sections (by model, plan limits, MCP servers, note), the range it opens on, and whether / what the
    one-line strip under the Agent Hooks queue shows. Prices moved there too (Usage · Prices).
  - AI Chat cost is real (your API keys); Claude Code / Codex cost is "≈" an estimate at API list prices.
  - No price for a model → cost "—" (or "+" when partly priced). Add prices in Settings → Modules → Usage ·
    Prices (e.g. `gpt-5*` for Codex).
- **Terminal** (terminal tab): a real terminal (xterm emulation in a PTY, via SwiftTerm) running your login
  shell, like Terminal.app: prompts, colors, tab completion, `cd`, vim / top / ssh / sudo, Ctrl-C all work.
  Clicking the Terminal tab puts the cursor in it (or click the terminal); it keeps focus between commands.
  While it has keyboard focus the notch stays open (moving the pointer away doesn't close it); click outside or
  press ⌃⌥N to close. The session keeps running when the notch closes. **New Session** (top right) ends the
  shell and everything in it and starts a fresh one (also offered after `exit`). ⌘C / ⌘V / ⌘A, ⌘K clears,
  ⌘+ / ⌘− text size. Option types special characters (not Meta). Same look as the AI Chat: 12.5 pt system font
  in its monospaced design (SF Mono; a terminal needs fixed-width columns) on the chat composer's background.
- **Lyrics** (off by default): Media tab → speech-bubble button, or Settings → Modules → Media · Lyrics. While
  music plays the collapsed notch grows one line (same width as the collapsed notch; long lines are
  truncated) and shows the current lyric in time with the song.
- **Mirror** (camera tab): mirrored camera preview; pick another camera (Continuity Camera, external) from the
  top-right button. The camera runs only while the tab is open. Shortcut: *Toggle Camera Mirror*.

### Default shortcuts (change in Settings → Shortcuts)

| Action | Default |
|---|---|
| Toggle notch | ⌃⌥N |
| Open AI Chat | ⌥Space (opens the notch until Phase 4 adds the chat) |
| Play / Pause media, Open File Tray | unset; works once you record one |
| Pomodoro (start / pause), Camera Mirror (open / close), Approve Agent | unset; work once you record one |

### Debug launch flags

Pass after `--args` with `open`, or as launch arguments in the Xcode scheme:

| Flag | Effect |
|---|---|
| `-notchdeck.debug.startExpanded YES` | Opens the notch (pinned) right after launch |
| `-notchdeck.debug.showsGeometryOutline YES` | Shows the red alignment outline |
| `-notchdeck.debug.ephemeralSecureStore YES` | Debug only: keeps license/API keys in memory, so no Keychain prompts. The trial restarts every launch. |
| `-notchdeck.theme frostedGlass` | Any setting key can be overridden this way (text values only: numbers like `notchdeck.agentServerPort` arrive as text and are ignored) |

### Licensing in development

```sh
node Server/license-proxy/dev-server.mjs     # local license server on http://127.0.0.1:8787
```

Debug builds talk to that server. With it running, in Settings → License:
- any key starting with `TEST-` activates (mock merchant), and
- the **master key** from `.env` activates as "Master (unlimited)".

---

## 3. Keychain permission prompt: development builds only

> **Users of released NotchDeck will never see this prompt.** The "NotchDeck wants to use your confidential
> information stored in … in your keychain" dialog is a side effect of how *development* builds are signed
> on this Mac. It is not part of the product, and released builds are designed so it can't appear.

### What the prompt is
macOS shows this dialog whenever an app reads a Keychain item **and macOS can't confirm the app is the same
one that created the item**. The wording ("confidential information") is fixed by macOS and is the same no
matter what the item holds, which is why it looks alarming.

### What NotchDeck stores in the Keychain (and what it never touches)
- **Only NotchDeck's own secrets:** the 7-day trial / license record and the AI API keys you enter
  (Claude, Gemini, custom endpoint).
- They live in **one** Keychain item named **"NotchDeck"** (service `com.notchdeck.NotchDeck`,
  account `secrets`).
- NotchDeck **never reads any other Keychain item**: not your passwords, not other apps' data. It only asks
  for that one item, by name.
- The item is **read once per launch** and kept in memory. Using the chat, refreshing model lists or the
  hourly license check never re-reads it.

### Why development builds show it
- There's no Apple code-signing certificate on this Mac, so every build is signed **ad-hoc**.
- An ad-hoc signature is derived from the app's exact binary, so **every rebuild gets a new signature**.
- A classic Keychain item remembers which app created it **by signature**. After a rebuild the signature no
  longer matches, so macOS asks once: "is this new build allowed?"
- Choosing **Always Allow** adds the current build to the item's allowed list; the next rebuild asks again.

### Why released versions don't show it
Release builds are signed with your **Developer ID** (required anyway for notarization and distribution),
which gives the app a **stable identity across every version and update**.
- **Data protection keychain (preferred):** signed builds use macOS's newer, app-scoped keychain (the same
  model as iOS). Items belong to the app's signing identity, and macOS never shows a permission dialog for
  them. This needs the build to carry an application identifier / keychain access group (part of the
  signing setup); NotchDeck detects whether it's available at launch.
- **Fallback, also prompt-free:** if a build can't use the data protection keychain, NotchDeck uses the
  classic login keychain. Because the Developer ID signature is stable, every version is recognized as the
  app that created the item, so there's still no prompt, including after updates.
- **First launch:** NotchDeck creates the item itself, so there's nothing to ask about.

### What was changed (2026-11-25)
- **Before:** Phases 2–4 kept one Keychain item **per secret** (license, Claude key, Gemini key) and re-read
  them **every time they were used** (each chat message, each model refresh, the hourly license check).
  On a development build that meant *several* prompts per launch, and repeated prompts after "Allow"
  (instead of "Always Allow").
- **Now:**
  - all secrets are in a single item, read once per launch (at most **one** prompt per rebuild in
    development, zero in release);
  - the existing separate items were merged into it automatically and then deleted;
  - signed builds use the data protection keychain;
  - the item is labelled plainly "NotchDeck" ("NotchDeck license and API keys" in Keychain Access).
  - Code: `SecretsVault` and `SystemKeychain` in `NotchDeck/Core/Licensing/KeychainHelper.swift`; tests in
    `SecretsVaultTests`.

### Bug fixed 2026-11-26: saved keys disappearing on every other launch
- **Symptom:** API keys (and the license record, same item) were "sometimes saved, sometimes not" across rebuilds.
- **Cause:** at launch the vault first looks in the data protection keychain. Development builds can *read*
  it (they get "not found") but can't *write* to it. The one-time "move from the login keychain" step then
  wrote the item back to the login keychain (the fallback) and **deleted that same item**. That launch still
  worked from memory; the next launch found nothing. Re-entering a key saved it again, and the launch after
  that deleted it again.
- **Fix:** the login copy is deleted only after a copy really lands in the data protection keychain.
  `KeychainRealTests` reproduces it against the real keychain under a throwaway service name (3 relaunches
  in a row), and cleans up after itself.
- Keys lost before the fix need entering once more; after that they persist across rebuilds. The
  once-per-rebuild "confidential information" prompt below is unchanged (development builds only).

### What to do while developing
- **When the prompt appears after a rebuild:** enter your Mac password and choose **Always Allow**. It won't
  ask again until the next rebuild.
- **To remove the prompt from development entirely (recommended):** Xcode → Settings → Accounts → add your
  Apple ID; then target **NotchDeck** → Signing & Capabilities → **Team** → choose it (a free personal team
  works). Builds then have a stable signature and stop prompting.
- **For quick UI work without the Keychain at all:** launch with
  `-notchdeck.debug.ephemeralSecureStore YES`. Secrets stay in memory only, so API keys and the trial
  record are forgotten when the app quits.

### Before shipping: confirm users won't see it
1. Build the release with your **Developer ID** signing.
2. Install it on a test Mac or a fresh macOS user account and run it: enter an API key, quit, relaunch,
   send a chat message. **No Keychain dialog should appear at any point.**
3. Check the log: `log show --last 5m --predicate 'subsystem == "com.notchdeck.NotchDeck" AND category == "Keychain"'`.
   The line "Data protection keychain unavailable" means that build fell back to the login keychain:
   still prompt-free with a stable signature, but worth fixing in the signing setup.
4. Install an update over it (same Developer ID) and repeat step 2.
- **Only exception to watch for:** if pre-release builds were ever given to people **unsigned/ad-hoc**,
  those people could see the prompt once when a signed build first takes over the item. Distribute
  betas signed with Developer ID to avoid it.

---

## 4. Things to consider ⚠️

### Signing and distribution
- **Keychain permission prompts are development-only:** see §3 for the full explanation.
- **Hardened runtime isn't applied to ad-hoc builds** (`codesign -dv` shows only `adhoc`). Notarization
  requires it, so check your Developer ID release build shows the `runtime` flag.
- **Distribution needs a Developer ID certificate + notarization** for the `.dmg` (spec §1). Not set up yet;
  step-by-step plan in `distribution.md` (local only). Direct download only: the Mac App Store is ruled out
  (NotchDeck can't run sandboxed: TCC resets, editing Claude Code / Codex settings, terminal, Apple Events,
  IOReport).

### Licensing
- **Release builds can't activate licenses yet.** `LICENSE_PUBLIC_KEY` (Release) is empty until you run
  `swift Scripts/license-keygen.swift` and paste the public key into `Config/NotchDeck.xcconfig`.
  The License pane says "activation isn't configured" until then.
- **The license proxy must be deployed** (Cloudflare Worker) and `LICENSE_API_BASE_URL` (Release) set to it.
  Steps: [`Server/license-proxy/README.md`](Server/license-proxy/README.md).
- **Debug uses a throwaway DEV keypair.** Its private half is only in `.env`; never ship it, and never
  reuse it for production.
- **Master key revocation is partial.** Changing `MASTER_LICENSE_KEY` stops *new* activations, but Macs
  already activated keep working (their receipts are signed and verified offline). Fully revoking them
  means rotating the signing key, which also invalidates every customer. Share it only with people you trust.
- **Production needs the master key set as a Worker secret:** `npx wrangler secret put MASTER_LICENSE_KEY`.
- **LemonSqueezy is going away** (payments stop 2027-03-31). The worker's `MERCHANT = "lemonsqueezy"` mode is
  obsolete; the plan is a Stripe mode with NotchDeck issuing its own keys (`distribution.md` Part 4). The app
  side (activate / deactivate endpoints, offline Ed25519 receipts, master key) doesn't change.
- **Refunds don't revoke offline receipts:** a refund can block *new* activations, but an already-activated Mac
  keeps working unless the app starts re-validating online (a decision for the release).
- **Trial tamper resistance is deliberately moderate.** The trial record is HMAC-signed with a secret
  embedded in the app and stored in the Keychain. It defeats deleting preferences, editing the record,
  copying it to another Mac, and rolling the clock back. Deleting the Keychain item itself resets the
  trial; that's accepted.
- If the Keychain can't be read at all, NotchDeck stays **unlocked** (it never punishes a user for a storage error).

### Permissions
- **Per-session permissions (default ON):** Settings → General → Privacy → *Ask for permissions every time
  NotchDeck opens*. macOS has no "allow until quit" option, so NotchDeck resets **its own** approvals
  (Automation, Calendars, Reminders, Camera, Screen Recording, Bluetooth, Downloads folder) with
  `tccutil reset <service> com.notchdeck.NotchDeck` at
  launch and at quit. Grants last while it runs; the next launch asks again. No admin rights needed.
  Turn it off to have macOS remember approvals normally.
  - Expect prompts at **every launch** (including launch at login): "control Spotify/Music" when a player
    is running, Calendars if you had connected it before, and, with Live Activities on, **Bluetooth** and
    **Downloads folder**. Camera asks when you first open Mirror. If that's too many, turn off the Bluetooth
    or Downloads watcher in Settings → Modules, or turn off per-session permissions.
  - A force quit / crash skips the quit-time reset; the launch-time reset covers that.
- **Automation (Music / Spotify):** NotchDeck triggers the prompt by sending the player a harmless
  "get player state" Apple event with a **10-minute timeout** on its own queue, and runs no player scripts
  until you answer. History:
  1. First media script triggered the prompt, but its 3 s timeout expired while the prompt was open, and
     macOS recorded **denied**.
  2. Switched to `AEDeterminePermissionToAutomateTarget(askUserIfNeeded: true)`: on this macOS it
     **blocked forever and never showed a prompt** (logs: requests never returned; Spotify never
     received a TCC request). "Ask Again" therefore did nothing.
  3. Now: a real Apple event (which makes the player raise the TCC request; confirmed in Spotify's log:
     `TCCAccessRequestIndirect … requesting access`) with a long timeout. The silent API is still used
     only with `askUserIfNeeded: false`, behind a 2 s deadline.
  While a prompt is open, `tccutil list` shows the entry as "denied"; that's normal.
  If you click *Don't Allow*, the Media tab shows a button to System Settings → Privacy & Security → Automation.
- **Automation prompt may not appear (open issue):** macOS can hold back Automation prompts for background
  agent apps like NotchDeck (Calendar prompts appear fine). When NotchDeck can't control a running player,
  the Media tab shows **"Allow NotchDeck to control Spotify"** with:
  - **Ask Again:** brings NotchDeck to the front, then re-asks (best chance for the prompt to show);
  - **Open Automation Settings:** switch on *NotchDeck → Spotify/Music* directly (guaranteed path).
- **Permission re-check every 15 s:** while Media or Calendar lacks permission, NotchDeck silently re-checks
  (`SessionPermissions.recheckInterval`) and starts working within ~15 s of you allowing it, with no relaunch.
- **Calendars:** first time, requested when you click *Connect Calendar*. With per-session permissions on,
  later launches ask again automatically.
- NotchDeck logs permission activity under subsystem `com.notchdeck.NotchDeck`, category `Permissions` / `Media`:
  `log show --last 5m --predicate 'subsystem == "com.notchdeck.NotchDeck"'`.
- Both are declared in `Config/NotchDeck.entitlements` (hardened-runtime Apple Events + Calendars) and
  have usage strings in `Config/Info.plist`. Without the entitlements, a hardened build fails silently.

### Media module
- **Only Music and Spotify for now.** The spec's fallback for browser/system audio (`mediaremote-adapter`)
  is **not implemented** yet. Apple locked down the private MediaRemote framework in macOS 15.4+, so that
  needs a separate helper; it's tracked in §6.
- **The visualizer is procedural**, not real audio levels (that needs a system audio tap + extra permission).
  It animates only while playing.
- **Event-driven, not polling.** Music/Spotify post a notification on every change; NotchDeck re-reads then,
  resyncs every 10 s while playing, and interpolates the position in between.
- AppleScript runs on one background serial queue with a 3 s timeout, so a hung player can't freeze the notch.
  Scripts check that the player is running first and never launch it.
- The output picker changes the **system** default output device (same as the Sound menu).

### File Tray
- **Dropped files are referenced, not copied** (bookmarks that survive moves/renames). Removing them from the
  tray never touches the originals. Dropped text/images and created zips are **staged copies** in
  `~/Library/Application Support/NotchDeck/Tray/`; removing those deletes the copy.
- Zip uses `/usr/bin/ditto` (what Finder's Compress uses). One file → `name.zip` with the file at the root;
  several → `NotchDeck Archive <date>.zip` with a folder inside.
- Drag-out is one item per drag.
- **How drops work now (third design, after two failed attempts):**
  - A native AppKit drag destination (`NotchContainerView`, the panel's content view) reads the drag
    pasteboard directly: file URLs → referenced items; PNG/JPEG/TIFF → staged image (TIFF saved as PNG);
    web links and text → staged `.txt`. SwiftUI's `onDrop` is no longer used.
  - The drop zone is the whole notch silhouette (+ slop), including the strip over the hardware notch.
  - **Drag detection polls** the mouse button + drag pasteboard (20×/s, pasteboard only while the button is
    held) because global event monitors aren't guaranteed to see events during another app's drag.
    While a drag is in flight the panel stops being click-through so it can receive it even when collapsed;
    it reverts on release.
  - The expanded notch now sits at `popUpMenu + 1` instead of `.screenSaver`: at 1000 it was **above** the
    system drag-image layer (500), hiding the dragged file and making drops unreliable. (Spec §2.2 said
    `.screenSaver`; this is a deliberate deviation.)
  - Not supported yet: **file promises** (e.g. some Mail attachments / Photos items that aren't real files yet).
- History: attempt 1 only accepted drops below the top strip; attempt 2 used SwiftUI `onDrop` on the whole
  shape but still didn't receive drops in real use.

### Calendar
- **Freshness:** local changes arrive instantly (`EKEventStoreChanged`). Remote accounts (iCloud, Google,
  Exchange) are asked to re-sync every 5 minutes, on wake, and when you press ↻. The list re-reads every
  minute so countdowns roll over.
- **What's hidden:** canceled events, events you declined, calendars you turned off, and all-day events if that
  toggle is off. All-day events never drive the collapsed banner. At most 60 events are listed.
- Calendar choices are stored as an *exclusion* list, so newly added calendars show up automatically.
- Fixed after first use: recurring events share one EventKit identifier across occurrences, which made SwiftUI drop
  rows; occurrences now get unique IDs. The first build also capped the notch list at 3 rows and 36 hours.
- **Reminders aren't integrated yet** (spec §3.6 mentions them; Phase 3 scope was the Calendar banner).
- **List + month calendar** (2026-11-28, Settings → Modules → Calendar → Layout; the plain list stays the default):
  the list on the left with a "SAT NOV 28" header and a **Today** button (back to today's events + this month; dimmed
  when already there; the week number was removed at the user's request), a month grid on the right (today in red,
  weekends dimmed, a dot under days with events, ‹ › to change month, the month name returns to today). Clicking a
  day lists that day's events (one EventKit query for the day; "‹ Upcoming" goes back). Dots come from one
  EventKit query per displayed month, re-run on every calendar refresh. The notch hugs this layout's height
  (content-fitted). Week starts on the system's first weekday.

### AI Chat
- **API calls are BYOK** (your keys, your bill). Keys live only in the Keychain. With the
  `-notchdeck.debug.ephemeralSecureStore YES` launch flag they're kept **in memory only** and vanish on
  relaunch, so launch without it when testing chat.
- **Claude:** raw HTTPS to `https://api.anthropic.com/v1/messages` (Swift has no official Anthropic SDK),
  `anthropic-version: 2026-10-21`, streaming SSE. **Per-model request shaping** from the Models API
  capabilities: adaptive thinking (summarized) only where `capabilities.thinking.types.adaptive.supported`
  (older models such as Haiku 4.5 would 400); `max_tokens` = min(32000, the model's limit). Hand-added IDs
  are guessed by family, and if one rejects thinking NotchDeck retries without it.
- **Model lists:** fetched at launch and when you save a key; cached in
  `~/Library/Application Support/NotchDeck/model-catalog.json`. Gemini's list is filtered to text-chat models
  (image "Nano Banana", Lyria music, TTS, transcription, embeddings, computer-use / Antigravity /
  Deep Research agents are hidden) and sorted newest first.
- **Refusal fallbacks are ON for Opus 5.5, Sonnet 5.5, Opus 5, Fable 5.2 and Fable 5.1** (`anthropic-beta: server-side-fallback-2026-07-01`,
  `fallbacks: "default"`): if Claude's safety classifiers decline, the API re-runs the request on a suitable
  model in the same stream, and the reply shows "Continued with …". If your account doesn't have that beta,
  NotchDeck retries once without it and stops sending it for the session. A refusal the whole chain declines
  shows "Claude declined this request" and discards the partial text. Haiku 5.5 has no server-side fallback.
- **History sends assistant text only** (no thinking blocks), which keeps every request valid across model
  switches and fallbacks; the model doesn't see its earlier private reasoning.
- **Gemini:** `streamGenerateContent?alt=sse`.
- **Custom endpoint:** any OpenAI-compatible `/chat/completions` streaming server (local LLMs, proxies); PDFs
  aren't sent to it.
- **Attachments:** images downscaled to 1568 px long edge (PNG, JPEG if >4.5 MB); PDFs ≤ 20 MB; UTF-8 text
  ≤ 400 KB. Anything bigger or binary is refused with a message, never silently truncated.
- **Screen selection** uses macOS `screencapture -i`; the first use asks for **Screen Recording** permission
  (also reset per session; `tccutil` may not be allowed to reset that one, and that's logged).
- **Chats are saved** as JSON in `~/Library/Application Support/NotchDeck/Chats/` (attachments included).
- **Tall layout:** the AI Chat tab expands the notch taller (Compact 300 / Medium 360 / Large 440 pt of content,
  capped at 70% of screen height). The window grows immediately and shrinks after the close animation, so no
  invisible strip blocks clicks.

### Agent Hooks (Claude Code & Codex)
- **Prompts are shown without IDE context (2026-12-05):** VS Code's extension sends `<ide_opened_file>`,
  `<ide_selection>`, `<browser_instruction>`… inside the prompt; the hook's copy showed them and lingered (the
  transcript parser dropped messages starting with `<`, so the two never matched). `AgentPromptText.typed`
  strips context blocks (keeps pasted content) in both places.
- **Claude Code:** its `http` hook type. The installer adds two entries to `~/.claude/settings.json`:
  a `PermissionRequest` hook (matcher `*`) POSTing to `http://127.0.0.1:47823/notchdeck/permission-request`,
  and a `Stop` hook POSTing to `…/notchdeck/stop`. No script is installed.
- **Codex:** Codex's hooks (same event names and decision schema as Claude Code: `PermissionRequest` with
  `hookSpecificOutput.decision.behavior`, and `Stop`) support only `command` handlers, not HTTP. So the
  installer writes `~/.codex/hooks.json` with one command per hook:
  `/usr/bin/curl -sf --max-time 590 -H 'Expect:' -H 'Content-Type: application/json' -H 'X-NotchDeck-Token: …'
  --data-binary @- http://127.0.0.1:47823/notchdeck/codex/permission-request || true`.
  Codex pipes the hook JSON to curl's stdin; NotchDeck's decision comes back on stdout. If NotchDeck is away,
  curl prints nothing and `|| true` exits 0, so Codex shows its normal prompt (a test runs this exact command).
  - **Trust:** Codex only runs non-managed hooks you've reviewed (`/hooks` in Codex, trust is per hook
    hash), so after installing or updating, trust both NotchDeck hooks once.
  - Codex needs a version with hooks (they're on by default; `[features] hooks = false` turns them off).
    NotchDeck only edits `hooks.json`, never `config.toml`.
  - Codex sends no "don't ask again" suggestions, so its cards have no **Always Allow**.
  - Codex runs `Bash` (commands may arrive as an argv array, which the card joins) and `apply_patch` (shown as a
    per-file +/− diff).
- **Both:** everything else in the files is preserved; a backup (`….notchdeck-backup`) is written first; a file
  that isn't valid JSON is never touched. **Remove Hook** takes exactly NotchDeck's entries out again
  (recognized by `/notchdeck/` in the URL or command).
- **Fail-safe, never fail-open:** NotchDeck doesn't set `onFailure: "block"`, and it never approves anything
  on its own. If NotchDeck is quit, the module is off, the request times out, or you don't answer within
  2 minutes, Claude Code just shows its normal terminal prompt. A denial or approval only ever comes from
  you clicking a button (or the approve shortcut).
- **Security:** the server binds to **127.0.0.1 only** (verified: unreachable from the Mac's LAN address) and
  requires a per-install token header (`X-NotchDeck-Token`, stored in NotchDeck's preferences and in the
  hook entry). Requests without it get 403. The token keeps other local software from injecting fake
  approval cards; it isn't a credential for anything else.
- **Port 47823, not 49152:** the spec's example port is the first port of macOS's ephemeral range, and on
  this Mac Cisco AnyConnect's `vpnagentd` already listens on 127.0.0.1:49152 (`lsof` can't see it without
  admin rights; `netstat -anv` can). Changing the port in Settings restarts the server and marks the hook
  **Needs update**; click it to rewrite the URL.
- **Takes effect in new sessions** (the agents read hooks at session start). It applies to **every** session of
  that agent on this Mac, including Claude Code inside VS Code.
- **Approval card keyboard (changed 2026-11-28):** the card **no longer takes keyboard focus**. While a card is
  on screen, Esc / ⌘↩ / ⌘⇧↩ are system-wide hotkeys (registered only then), so you keep typing in your app.
  Taking focus meant handing it back on collapse by hiding and re-showing the panel, which made the collapse after
  answering stutter (reported by the user); a pointer resting on the notch could also re-open it right away, so
  after the last answer the notch waits for a fresh hover. Older notes, kept for history: when a card appeared,
  the notch took keyboard focus so Esc / ⌘↩ / ⌘⇧↩ worked immediately. Keystrokes typed
  meanwhile go to the card, not your terminal; focus returns where it was once the last request is answered.
  Plain Return does nothing, so a stray Return can't approve. The keys are handled by NotchDeck directly
  (a key monitor), because SwiftUI shortcuts and Escape didn't reliably reach the non-activating panel: the
  first build's keys didn't work at all (reported 2026-11-26). The global *Approve Pending Agent Request*
  shortcut works any time.
- **"Always Allow"** sends back Claude Code's own suggestion (`permission_suggestions` → `updatedPermissions`),
  so the rule lands where Claude Code proposed (usually the project's local settings).
- **Diff preview** shows the changed lines between `old_string` and `new_string` with 2 lines of context;
  it's a preview, not a full diff of the file.
- **Live activity (2026-11-28).** The installer also adds `UserPromptSubmit`, `PreToolUse`, `PostToolUse`
  (matcher `*`), `SessionStart` and `SessionEnd` hooks to `/notchdeck/event` (`/notchdeck/codex/event` for Codex,
  whose curl gets `-o /dev/null` so it can never print a decision). They're answered immediately with an empty
  body, so they never change what the agent does. `PostToolUseFailure` is deliberately not installed (older
  Claude Code versions might reject an unknown event in settings). Hooks installed by an older NotchDeck (same
  port + token, only missing these events) are **upgraded automatically when the module starts** (backup first,
  logged in the tab's Recent list); nothing is upgraded from tests or the Settings pane.
  - `AgentSessionStore` keeps up to 8 sessions (6 h; ended ones 30 min). Hooks set the phase instantly
    (thinking / running a tool / waiting for approval / finished). Conversation content (prompts, replies,
    thinking, tool calls with ✓/✗) is read from the session's transcript (`transcript_path`: Claude Code's
    `~/.claude/projects/…jsonl`, Codex's rollout file): last 768 KB only, parsed off the main thread, debounced
    200 ms, and **only while the Agents tab is on screen** (otherwise the session is marked and re-read when the
    tab opens). Titles: Claude's `ai-title` / `custom-title` lines, Codex's `~/.codex/session_index.jsonl`.
    Sub-agent (sidechain) and meta lines are skipped. Pressing Esc in Claude Code sends no hook, so a session
    with no hook for 15 min shows as idle.
  - **Styles** (header buttons or Settings → AI & Agents): *Progress* (Notchnook-like: agent + session title,
    steps ✓ / ▶ running / ✋ waiting / "Thinking…", and the latest message or the waiting request in a bubble;
    the notch hugs it, and grows tall only for a diff / file preview), *Conversation* (chat bubbles + inline
    thinking / tools, request pinned below), *Compact* (the original card + status). Several sessions → a picker.
- **Permission modes (2026-11-28).** Shield menu in the Agents header, or Settings → AI & Agents:
  - Claude Code → `permissions.defaultMode` in `~/.claude/settings.json`: Manual = `default` (key removed),
    Edit automatically = `acceptEdits`, Plan = `plan`, Auto = `auto` (Claude Code 2.1.266 accepts `acceptEdits,
    auto, bypassPermissions, default, dontAsk, plan`, with `manual` as an alias of `default`).
  - Codex → `~/.codex/config.toml` top-level keys (edited line by line, comments and tables untouched, backup
    first): Ask for approval = `on-request` + `workspace-write` + `approvals_reviewer = "user"`; Approve for me =
    the same with `approvals_reviewer = "auto_review"` (Codex's `--approve-for-me`); Full access = `never` +
    `danger-full-access`. Values were read from the Codex CLI bundled in ChatGPT.app (0.171).
  - The running Claude Code session can switch too: the card's ⋯ → "Allow, then switch this session to…" answers
    with `updatedPermissions: [{type: setMode, mode, destination: session}]`. Codex has no such answer.
- **Answered elsewhere (2026-11-28).** In VS Code, Claude Code runs the PermissionRequest hook *alongside* its
  own dialog and, when you answer the dialog, just ignores the hook's result; it doesn't close the HTTP request, so
  the card used to wait for the 2-minute hand-back. NotchDeck now closes it (empty answer, logged "Allowed / Denied
  / Answered in Claude Code") when: a `PostToolUse` for the same session + tool + input arrives (allowed); the
  session's `Stop` / `UserPromptSubmit` / `SessionEnd` arrives; or the transcript (watched with a DispatchSource
  file watcher, no polling) gets the result for the matching tool call: the request carries no `tool_use_id`, so
  it's matched by tool name + exact input, ignoring identical earlier calls that already had results. A denial
  writes "The user doesn't want to proceed…" right away; an allowed long-running command (a build) only shows when
  it finishes. Codex: hooks only (no transcript matching).
- **Key hints:** each card button shows its key underneath (esc / ⌘⇧↩ / ⌘↩).
- **Card keys from any app (2026-11-28).** While a card is on screen, ⌘↩ / ⌘⇧↩ are registered as global hotkeys
  (KeyboardShortcuts names `approvalCardApprove` / `approvalCardAlwaysAllow`, disabled before their handlers
  exist and enabled only while a card is visible), so they work after you click back into the terminal. Esc stays
  local (never grabbed from other apps). The card also re-takes keyboard focus whenever it reappears (hover, tab
  click). Before, the keys only worked while the notch kept focus, and a click outside closed the card.

### System monitor
- **Sources (all without admin rights):** CPU usage per core from `host_processor_info`; which cores are
  efficiency vs performance from the device tree (`cluster-type`, on this M4: CPUs 0–5 E, 6–9 P); memory from
  `host_statistics64` ("Memory Used" = app + wired + compressed, like Activity Monitor), swap from `vm.swapusage`,
  pressure from `kern.memorystatus_vm_pressure_level`; GPU % from IOKit `PerformanceStatistics`; power and
  cluster/GPU frequency from **IOReport** (the same counters macmon reads; asitop needs `sudo powermetrics`
  instead), combined with the `pmgr` frequency tables (`voltage-states1-sram` E, `5-sram` P, `9` GPU).
- **IOReport is a private Apple interface**, loaded at runtime with every symbol checked. If a macOS update
  removes or changes it, power and frequencies show "—" and everything else keeps working. (Private APIs are
  fine for a notarized direct download; they'd be a problem only for the Mac App Store.)
- **CPU watts show "—" on this M4 / macOS 27:** IOReport's CPU energy channels read 0 even under load (probed
  2026-11-26); GPU energy works. "—" means *unavailable*, never zero; it gets a tooltip saying why.
- **Color** is selectable (Settings → Modules → System Monitor → Color: rose / violet / blue / teal / amber /
  graphite, the visualizer's palette without "Match Album Art"); default blue. Passed down as the
  `monitorAccent` environment value.
- **Colors** follow the bundled data-visualization guidance: one accent color for magnitude (usage fills,
  sparkline "now"), a same-hue track behind meters, status colors only for memory pressure and thermal state,
  always with an icon and label. Contrast checked on the black surface (all pass) and the dark glass surface
  (critical red is 2.6:1 there, covered by its visible label).
- **Overview styles** share one metric model (`OverviewMetric`: label, value, detail, 0–1 fraction, history).
  A nil fraction (GPU unavailable) draws an empty track and a grey "—", never a 0% bar. Styles are trial
  options while the user picks a favourite; the unpicked ones can be deleted later.
- 250 ms sampling is noticeably busier than 1 s (four IOReport reads a second) but still only runs while the
  tab is open. 1 s stays the default.
- High CPU is not shown as an error (it's usage, not a fault), so cores stay blue at any load.
- **Content-fitted height:** the System tab measures its own natural height and the notch (and its window)
  sizes to it (`ExpandedLayout.fitted`), clamped between a small minimum and the tall layout. On this Mac:
  window 355 pt (notch 319 + shadow) instead of 428 with the old tall layout. Before the first measurement it
  briefly uses the tall layout, then glides to the fitted size. Other modules can opt in by adding themselves
  to `ExpandedLayout.contentFittedModules`.
- Debug flag to open a given tab at launch: `-notchdeck.debug.startExpanded YES -notchdeck.debug.startModule systemMonitor`
  (any module's raw name).

### Live Activities
- **Bluetooth rows (fixed 2026-12-05):** AirPods show up in IOBluetooth as several connected entries (your name
  for them, a model-named one with the battery levels, an unnamed LE companion). Unnamed entries are skipped;
  headphone entries that belong together are merged (`BluetoothDeviceInfo.merged`: your name + the L / R levels;
  other devices merge only on identical names); one toast per device (30 s); and every update re-checks
  `isConnected()` because companion entries never got disconnect notifications (they lingered after the AirPods
  were put away).
- **Battery:** IOPowerSources run-loop notification (no polling, no permission) plus the `AppleSmartBattery`
  driver for watts (voltage × instant current; signed value can arrive as an unsigned 64-bit number), cycle
  count and health (raw max ÷ design capacity). Watts refresh every 3 s only while the tab is open. Desktops
  have no battery: the card and toggle are disabled.
- **Bluetooth battery levels use undocumented properties** (`batteryPercentLeft/Right/Case/Single` on
  `IOBluetoothDevice`), each checked with `responds(to:)` before reading, so a macOS change just hides the
  levels. Magic accessories come from their HID service's `BatteryPercent`. Devices already connected at
  launch are listed but don't toast (3 s quiet period). The toast waits 1.5 s so AirPods levels arrive first.
- **Downloads:** kqueue DispatchSource on the folder (write / rename / link), 0.6 s debounce, then a file is
  reported once its size is stable for 1 s. The first read runs off the main thread because it blocks while
  macOS shows the Files & Folders prompt. If access is denied, the card says where to allow it.
- Toasts are one at a time; a newer one replaces the current one (`NotchToastCenter`).
- **Not hands-on tested yet** (need real events): plugging/unplugging, AirPods connecting, a real browser
  download. The logic is unit-tested, including a simulated `.crdownload` → final-name rename.

### Pomodoro, To-Dos, Mirror
- Pomodoro state is stored in UserDefaults (`notchdeck.pomodoro.state`) so a running timer survives a quit; a
  phase that ended while NotchDeck was closed advances quietly on launch (no chime). Turning the module off
  pauses a running timer. Skipped focus sessions don't count.
- To-Dos are plain JSON (dates as exact Doubles). An unreadable file is copied to `todos.unreadable.json`
  instead of being overwritten.
- Mirror: `AVCaptureSession` on its own serial queue; started on tab appear, stopped on disappear (closing the
  notch turns the green light off). Needs the hardened-runtime camera entitlement (added) and
  `NSCameraUsageDescription`; Continuity Camera is allowed via `NSCameraUseContinuityCameraDeviceType`.

### Phase 7 modules
- **Menu bar drawer not built.** On this Mac (macOS 27) the system already hides overflowing menu bar
  items behind its own **"Show Hidden Menu Bar Items"** button right of the notch, and only Apple's visible
  items (Battery, Wi-Fi, Control Center, Clock) are exposed to other apps through Accessibility; hidden
  third-party items (NotchDeck's own icon included) can't be listed or opened individually. The old
  per-item status windows are gone too (the whole bar is one `MenuBarAgent` window). A drawer could only
  press Apple's button, so it was skipped. Checked 2026-11-26 with CGWindowList and AX probes.
- **Usage sources:** Claude Code `~/.claude/projects/**/*.jsonl` (assistant lines' `message.usage`, de-duplicated
  by message ID + request ID, since one message is logged once per content block; `quotaLimits` for plan
  limits; `mcp__<server>__` tool calls for MCP use). Codex `~/.codex/sessions/**/rollout-*.jsonl`
  (`token_count` events: `last_token_usage` counted when the running total grows; cached tokens are inside
  OpenAI's input count and are split out; `rate_limits` for plan %). MCP config from `~/.claude.json`,
  `<project>/.mcp.json`, `~/.codex/config.toml`. Only usage fields are read; nothing leaves the Mac.
  Files are read incrementally (byte offsets); a cheap substring pre-filter skips the huge request lines.
  First scan of this Mac's logs: 0.24 s; refreshes ~2 ms. **Since 2026-11-28 there's no polling:** the logs are
  re-read when you click the Usage tab (or its ↻), and once per launch the first time usage is shown. Opening /
  closing the notch and finished agent tasks don't trigger a scan.
- **Plan % accuracy (checked 2026-11-28):** the numbers that went stale came from `~/.claude.json`'s
  `cachedUsageUtilization`, which Claude Code only refreshes now and then (the hit-the-limit / reset times were right
  because those come from `quotaLimits` in the transcripts). The live source is the status line, which wasn't
  connected; it is now. Live snapshots are pushed after every Claude Code response (no scanning) and saved to
  `Application Support/NotchDeck/claude-plan-live.json`, so a relaunch shows the last live numbers instead of the
  stale cache (the newer of the two wins). Limitation: plan usage from claude.ai / the desktop app only shows up
  after the next Claude Code response.
  - **Rechecked later on 2026-11-28 (still wrong for the user):** no live snapshot ever arrived. The user works in
    Claude Code's **VS Code extension**, which doesn't run custom status line commands (the CLI in a terminal
    does). And Claude Code writes `cachedUsageUtilization` only after fetching `GET /api/oauth/usage`, which it
    does when `/usage` is opened or a limit is hit (at most every 5 min; it ignores its own copy after 1 h:
    constants `rxo = 300000`, `nxo = 3600000` in 2.1.266). Transcripts only carry `quotaLimits` when a limit is
    hit. So in VS Code there is no passive live source. NotchDeck now treats plan numbers over an hour old as
    "last known" (dimmed, amber note: run /usage in Claude Code to refresh), and the Agents strip hides them.
  - **Live from Claude Code's sign-in (built 2026-11-28, the user approved it; off by default for others).**
    `ClaudeUsageAPI`: reads the login-keychain item **"Claude Code-credentials"** (`{"claudeAiOauth": {accessToken,
    expiresAt (ms), …}}`) with `SecItemCopyMatching`, then `GET https://api.anthropic.com/api/oauth/usage` with
    `Authorization: Bearer …` + `anthropic-beta: oauth-2025-04-20` (exactly Claude Code's own /usage request,
    verified in the 2.1.266 binary). Response = `{five_hour: {utilization, resets_at}, seven_day: …}`, the same
    shape as the saved copy. Only on a Usage tab click (at most once a minute) or when the option is turned on.
    The token is **read-only, in memory only** (never saved / logged), read once per launch and again only when it
    expires or gets a 401; NotchDeck never refreshes it (that would rotate it and sign Claude Code out).
    **Exception to "no alarming Keychain prompts", approved by the user:** macOS asks once per build (ad-hoc
    builds look new) whether NotchDeck may read that item; choose Always Allow. Setting: AI & Agents → Usage →
    *Live plan usage from your Claude sign-in* (`notchdeck.usage.claudeLiveFromSignIn`); the Usage tab also offers
    "Get live Claude numbers…". The result is saved like a status-line snapshot (`claude-plan-live.json`,
    percentages only). The status line stays useful for Claude Code in a terminal.
- **AI Chat usage** comes from the API responses (Anthropic `message_start` / `message_delta` usage, Gemini
  `usageMetadata`, OpenAI-compatible `stream_options.include_usage`) and is saved to
  `Application Support/NotchDeck/usage-chat.json` (90 days).
- **Prices:** built-in table = Anthropic's pricing page fetched 2026-11-26 (incl. 5 m / 1 h cache writes,
  per-model cache-read rates, Haiku 5.5's 5× above 100K-token prompts, fast mode 2×, US-only 1.1×). No OpenAI or
  Gemini prices are built in (not verified); add them as custom rows. Update the table when prices change.
- **Lyrics** come from lrclib.net (free, no key). When on, each new track's title / artist / album / length is
  sent there (said in Settings). Exact match first, then search by title + artist within ±4 s of the length.
  Results cached per track for the session.
- **Lyric timing (fixed 2026-11-26, user saw lyrics lagging on Bluetooth):** three causes, all fixed:
  1. My "redraw only at line changes" optimization scheduled redraws at exactly a line's start; rounding could
     land a hair before it and keep showing the *previous* line until the next redraw (a whole line late).
     Redraws now land 20 ms after, with 1 ms tolerance when picking the line.
  2. Positions were timestamped when the AppleScript reply arrived (100–200 ms after the position was taken;
     later still with Music and Spotify both open). Now stamped at the round trip's midpoint (`readAt`).
  3. Bluetooth / AirPlay output delay: the position is the player's, but you hear it later (this Mac's
     "gusher 3.0" headphones report ~171 ms). `OutputLatency` reads the default output device's latency +
     safety offset + buffer + stream latency from CoreAudio and subtracts it.
  Lines show 0.1 s early. Settings → Modules → Media · Lyrics → *Timing* nudges ±1 s in 0.1 s steps.
  Verified against Spotify on Bluetooth: three captures each showed the line being sung at that moment. Hover / clicks pass through the lyric
  strip (it's below the hover zone).
- **Terminal** uses SwiftTerm **pinned to exactly 1.10.1** (Feb 2026). Releases from 1.11.0 on apply a
  package *build plugin* to the macOS library, which Xcode makes you trust separately (and `xcodebuild`
  needs `-skipPackagePluginValidation`); 1.10.1 is the last without it. Revisit when upgrading.
  The shell starts as a login shell (`-zsh` argv[0]) with `TERM=xterm-256color`, in your home folder, the
  first time the tab opens. One `NotchTerminalView` is kept by `TerminalSession` and re-attached each time
  the tab is shown. `needsPanelToBecomeKey` is overridden so a click gives the non-activating panel keyboard
  focus. SwiftTerm sometimes reports the raw `waitpid` status as the exit code; it's decoded.
  (Replaced the one-shot Command Runner, which the user found unreliable.)
  - **Typing stopped after the first Return (reported 2026-11-26):** most likely SwiftUI taking keyboard focus
    back from the embedded AppKit terminal when the tab redrew (the shell retitles the window on every command).
    Fix: the hosting container watches the window's first responder and hands focus back to the terminal when
    anything other than a text field takes it (only while the panel is key and you'd been typing there); title
    updates no longer cause redraws. Not reproducible in unit tests (test windows can't become key), so
    confirm by hand.
  - New Session builds a new terminal view; the old one's delegate is detached first, because its exit report
    can arrive after the new shell starts.
  - **Pasted text was invisible until run (fixed 2026-12-05):** zsh highlights pasted text in reverse video
    (`ESC[7m` … `ESC[27m`); SwiftTerm draws that by inverting the default colors, and with the terminal's clear
    background the text turned dark and its highlight stayed transparent. `TerminalInverseRewriter` (in
    `NotchTerminalView.dataReceived`) turns those two sequences into a gray background highlight, carrying a
    sequence split across reads.
- **Camera light after leaving Mirror:** the camera used to stop only when the Mirror view was removed (after
  the tab-switch fade) and the stop then queued behind any start in progress. Now the panel controller turns it
  off the moment Mirror stops being the visible tab (tab switch or collapse) and cancels a pending start.
- Tab strip now scrolls sideways when the enabled modules don't fit (14 modules).

### Staying on screen through Space switches (2026-12-05)
- macOS hides every all-Spaces window (`canJoinAllSpaces`) while a Space switch / Mission Control animates and
  shows it again ~1 s later; no public setting avoids it. `NotchWindowSpace` puts the panels into a window-server
  space of their own (`CGSSpaceCreate`, level `Int32.max`, `CGSShowSpaces`, `CGSAddWindowsToSpaces`), the approach
  other notch apps use. **Private API:** every function is looked up with `dlsym` (missing → nothing changes) and
  Settings → General → Displays → *Keep the notch on screen while switching Spaces* (default on,
  `notchdeck.keepsNotchDuringSpaceSwitch`) turns it off. Measured with off-screen windows: at `Int32.max` (and 0)
  windows still stack by window level (drag image 500 and tooltips 200 above the notch, menus as before); levels
  1–100 put the space above everything, so those aren't used. After the focus hand-back (order out / in) the
  panel is re-added to the space. Persistence through a real swipe is confirmed only by the user.

### Notch position (2026-12-05)
- Settings → General → Displays → *Notch position*: Left / Camera notch / Right / Custom + slider
  (`notchdeck.notchPosition`, 0…1, 0.5 = the camera notch; the slider snaps to the middle). Off the camera notch it's
  a menu-bar pill (`kind = .fallbackPill`, menu-bar height, `NotchPlacement.edgeMargin` 8 pt from the edge) that
  may cover menu items; closed, clicks pass through it. Expanded, it's centered on `expandedCenterX` (the pill,
  clamped so the notch stays whole on screen); the collapsed silhouette is drawn at `collapsedOffsetX` and slides
  into place when opening. The panel frame is centered on `expandedCenterX`.

### Appearance of controls (2026-12-05)
- The notch window is forced to **Dark Aqua** (and SwiftUI `colorScheme .dark`). AppKit-drawn controls (menus'
  labels like the audio-output icon and the chat's model name, text fields) ignore SwiftUI colors and used the
  system appearance: black on black in Light mode.

### Stickies (2026-11-28)
- Notes in `Application Support/NotchDeck/stickies.json` (Codable `StickyNote`: text, color, dates). Typing saves
  600 ms after you pause and on quit (`flush()`); colors, adds and deletes save at once. Delete of a non-empty note
  offers Undo.
- Carousel: the middle note is a `TextEditor`, neighbors are previews (scaled, faded, masked at the edges); click a
  neighbor to bring it to the middle. Scrolling uses a local `.scrollWheel` monitor (only while the tab is shown,
  only over the carousel): trackpad deltas move the notes with your fingers and settle on the nearest note when
  the gesture ends (rubber band at the ends; momentum ignored); a mouse wheel moves one note per click. While
  typing, vertical scrolling over the middle note scrolls its text instead.
- Editing a sticky doesn't hold the notch open (unlike a chat draft): it's already saved.
- **2026-12-05:** each trackpad gesture locks to one direction: sideways moves between notes, up / down scrolls a
  long note's text (the middle note's editor; scroll bars show when it overflows). A mouse wheel scrolls text;
  Shift-wheel (or a tilt wheel) moves notes. **Edit keys:** NotchDeck has no Edit menu while the notch has
  focus, so ⌘X / ⌘C / ⌘V / ⌘A / ⌘Z / ⌘⇧Z (and ⌥⇧⌘V plain paste) are handled by `NotchPanel.performKeyEquivalent`
  for whatever text view has focus (Stickies, To-Dos, AI Chat); paste in Stickies was unreliable before.
- "+" makes the notch key and focuses the new note (the panel normally takes focus only on a text-field click).

### Performance and the glass / black notch (fixed 2026-11-26)
- **Glass ↔ black flipping:** the collapsed notch on a real notch display was always pure black (to vanish into
  the camera housing), even with wings / lyrics showing, while hover (peek) used the theme. So on the desktop
  it flipped black ↔ glass as the pointer came and went (invisible on a black full-screen menu bar). Now black
  only when the collapsed notch is exactly the housing (nothing beside / below it), fading over 0.25 s, and no
  blur view is kept behind it then (an invisible live blur still costs the window server).
- **Pulsing background (likely cause, not confirmed visually):** `NotchMaterialView.updateNSView` re-assigned
  `material` on every SwiftUI update; re-setting it can rebuild the blur. Now only changed properties are set.
- **CPU:** the Usage scanner was the main CPU consumer while Claude Code was busy: its pre-filter let
  user / request lines through (they contain "assistant" and "usage"), each was JSON-decoded, and timestamps
  went through ISO8601DateFormatter. Now: exact `"type":"assistant"` + `"output_tokens"` pre-filter, a manual
  timestamp parser, regex-free model-name normalization, a price cache, cached summaries (recomputed only
  when records or prices change), and no republish when a refresh finds nothing new.
- **Visualizer runs in the render server (2026-11-26):** the bars / wave were a SwiftUI `TimelineView` at 30 fps,
  and every frame re-laid-out the whole notch window. They aren't audio-driven (macOS doesn't share other apps'
  levels), so they're now looping Core Animation keyframes (`VisualizerLayerView`): bars loop every 6 s (each
  bar's frequencies rounded to whole cycles per loop, so the loop is seamless), the wave every 2π/6 s. NotchDeck
  does no per-frame work, and the motion is smoother (display refresh rate).
  Measured, Release build, collapsed, Spotify playing, glass + wave + lyrics (30 s CPU-time averages):
  **CPU 10–13 % → 4–6 %, wakeups ~1,000/s → ~340/s, main thread ~98 % idle.** (Debug builds use ~2× the
  CPU of Release.) Most remaining wakeups are system threads, chiefly the global mouse-move monitor that
  hover detection needs (only while the mouse moves).
- Lyric line redraws are scheduled at each line's start time (re-planned on pause / seek / track change)
  instead of polling 5×/s.
- Measured on this Mac (collapsed, Spotify playing, glass): NotchDeck ≈ 9.5 % CPU averaged over 10 s (from
  `ps` CPU time; `top` / `sample` readings overstate it). WindowServer ≈ 37 % without NotchDeck vs ≈ 45 % with
  it: the glass blur behind the 30 fps visualizer.

### Release builds and library validation
- A **Release** build that's ad-hoc signed with the hardened runtime **won't launch**: library validation
  rejects the embedded Sparkle framework ("mapping process and mapped file have different Team IDs").
  Debug builds aren't affected. Signing with a Developer ID team (already a release step) fixes it, since
  everything gets re-signed with one team. For local performance measurements:
  `xcodebuild … -configuration Release -derivedDataPath build/PerfRelease ENABLE_HARDENED_RUNTIME=NO build`.

### Clipboard
- **macOS asks before an app reads what other apps copied** (`NSPasteboard.accessBehavior`, macOS 15.4+).
  Polling `changeCount` never asks, but reading the contents would show a prompt *on every copy* unless the
  app is set to **Allow** in System Settings → Privacy & Security → **Paste from Other Apps**. So:
  - set to Allow → the history records by itself;
  - not set yet (`default` / `ask`) → nothing is read automatically; the tab explains the setting and offers
    *Grab Current Clip* (one read, which may show macOS's prompt; that first prompt is also what makes
    NotchDeck appear in that settings list);
  - set to Deny → the tab says so.
  The setting is re-checked every 3 s, so switching it on takes effect without a relaunch. It is **not** reset
  by per-session permissions (it isn't a `tccutil` service).
- Skips clips marked `org.nspasteboard.ConcealedType` / `TransientType` / `AutoGeneratedType` and 1Password's
  marker. Copying a clip back is not re-recorded. Images over 12 MB are skipped.
- Kept in memory only, on purpose: clipboard history often contains secrets.

### Hover / collapse state machine
- **Bug fixed 2026-11-26 ("sometimes it doesn't collapse when the pointer leaves"):** pointer-exit collapse
  was skipped whenever the panel had keyboard focus. The panel gets focus from a text field click (AI Chat,
  To-Dos), the chat shortcut or an approval card, and **keeps it until the notch closes**, even after
  switching to a tab with no text field. So after using any text field the notch only closed on a click
  outside. Plain button clicks don't give focus (checked experimentally), which is why it looked random.
  Now only *unsent text in the focused field* holds it open.
- Shortcut holds (`isPinnedOpen`) are tied to the module they opened (`pinnedModule`); a tab click on another
  module ends them (and collapses right away if the pointer has already left). The whole-notch toggle has no
  module and keeps its hold.
- `CollapseBehaviorTests` drive the real `NotchPanelController` with a simulated pointer
  (`pointerLocation` is injectable). Their panels are **ordered out and transparent**: an earlier version
  showed real panels on the screen, which opened and closed the notch by itself while the tests ran.
  They can't give the panel real keyboard focus without stealing it from your app, so the "focus left over
  from a text field" case is covered by an empty focused text field instead.
- The close delay used to be a fixed 220 ms; it's now the *Hover close delay* setting (default 200 ms).
- Under the full parallel test run the main thread is busy, and the 200 ms collapse can take ~0.6 s; tests
  wait for the state (up to 3 s) instead of sleeping a fixed time.
- Known flaky (pre-existing): `requestIsWithdrawnWhenClaudeCodeHangsUp` failed once under load.
- **Fixed-size window (2026-12-05).** Switching tabs made the notch twitch up and down: the window was resized
  for each layout (grow at once, shrink 0.5 s later) and AppKit showed the old content for a frame at the new
  size; the delayed shrink also landed at the end of the collapse after answering a card (the "laggy" collapse).
  The panel now always has the tall layout's frame (`tallPanelFrame`) and never resizes; instead
  `updateMouseAcceptance` sets `ignoresMouseEvents` from the pointer position on every move / state / tab change,
  so only the drawn notch takes clicks (collapsed: nothing; peek: the peek shape; expanded: the shape, or
  everything while a dropdown is open; a file drag: the whole window). Fitted tabs start from the standard height
  until measured (they used to start tall, so the notch went up, then down). The last card's answer starts the
  collapse before the card is removed.
- **Dropdowns (2026-11-28):** SwiftUI `Menu`s are NSMenus whose items hang below the notch; moving onto them
  counted as leaving and closed it. `NSMenu.didBegin/EndTrackingNotification` now set `isMenuOpen` (no pointer-exit
  or click-out collapse while open) and, after it closes with the pointer outside, `holdsUntilPointerReturns`
  (pointer-exit waits until the pointer comes back inside once; a click outside still closes).
- **2026-11-28:** `collapseForWorkspaceChange()` (Space switch / Mission Control) + `requiresFreshHover`;
  `holdsOpenForApproval` blocks click-out / pointer-exit / workspace collapses while a request waits.
  `WorkspaceTransitionMonitor` owns the NSWorkspace + Dock AX observers. Tests cover all three.
- **Unit tests never touch the real agent configs (2026-11-28):** the test host's `DependencyContainer` gives the
  hook store temp config URLs and a temp status-line script. Before, the collapse harness used the real
  `~/.claude/settings.json`, and its random token would have been written into the real status-line script.

### Updates (Sparkle)
- **Sparkle stays dormant** until `SPARKLE_FEED_URL` (https) and `SPARKLE_PUBLIC_ED_KEY` are set in
  `Config/NotchDeck.xcconfig`. Generate the EdDSA key with Sparkle's `generate_keys` tool (it stores the
  private key in your login Keychain), and host an `appcast.xml`.

### Architecture decisions that differ from the spec
- **Settings uses its own window** (`SettingsWindowController`: toolbar tabs + SwiftUI panes) instead of
  SwiftUI's `Settings` scene, because a Dock-less agent app can't open that scene reliably. ⌘, is routed to it.
- **The notch's shadow is drawn in SwiftUI**, not by the window (`hasShadow`), because window-server
  shadows lag behind the animated shape.
- **Fixed-size panel.** The window never resizes; only the drawn silhouette animates (smooth at 120 Hz).
  Transparent, click-through regions make this invisible to the user.
- **Collapsed state is click-through** (`ignoresMouseEvents`), so menu bar items beside the notch keep working.
- **The collapsed notch is pure black only while it's exactly the camera housing** (nothing beside or below it),
  so it disappears into the hardware. With wings or lyrics showing it follows the theme (glass). Changed
  2026-11-26; it used to be black whenever collapsed, which flipped glass ↔ black on hover.
- **The chat model picker stores a concrete model** (`ChatModelRef`: provider + ID) from live model catalogs.

### Verification gaps
- **Screen capture was blocked** in the environment that built Phases 1–2, so the visual look (notch
  alignment, glass rendering, Settings panes) was verified by geometry/window inspection and tests,
  not by eye. Check visually on your Mac.

---

## 5. Secrets and configuration

| File | Committed? | Contains |
|---|---|---|
| `.env` | ❌ git-ignored (mode 600) | `MASTER_LICENSE_KEY`, DEV `SIGNING_KEY_JWK`, `MERCHANT`, `PRODUCT_ID` |
| `.env.example` | ✅ | The same keys, blank, as a template |
| `Config/NotchDeck.xcconfig` | ✅ | License API URL, **public** keys, purchase URL, Sparkle feed/key |
| `Config/Info.plist` | ✅ | Pulls the xcconfig values into the app's Info.plist |
| Keychain (`com.notchdeck.NotchDeck` / `secrets`) | — | One item holding the trial/license record and API keys |
| `distribution.md`, `business-and-taxes.md` | ❌ git-ignored (user's private planning notes) | Release plan; CA business / tax notes |
| `~/Library/Application Support/NotchDeck/claude-statusline.sh` | — (outside repo, mode 700) | Status line script with the local hook token (only after Connect) |
| `~/Library/Application Support/NotchDeck/` | — | todos.json, stickies.json, usage-chat.json, claude-plan-live.json, chat history, model catalog, tray staging |

Never commit `.env`. The app binary contains only public keys; the master key and signing private key
exist only in `.env` and Cloudflare secrets.

---

## 6. Features

### Done
- **Notch window** (Phase 1): borderless non-activating panel aligned from `NSScreen.auxiliaryTopLeftArea/RightArea`;
  fallback top-center pill on displays without a notch; peek → expand spring animations; continuous-curvature
  silhouette with flared "ears"; Classic Black and Frosted Glass (HUD material, 1 pt specular border, ambient glow).
- **Displays:** notch display only / follow active screen / all displays; rebuilds on display changes.
- **Settings** (Phase 2): General (launch at login, menu bar icon, displays, hover delay 0–500 ms, auto-collapse),
  Appearance (theme, size preset, visualizer style, accent color, hide idle pill), Modules (enable + drag to reorder),
  Shortcuts (7 global recorders), AI & Agents (Keychain API keys, model tier, system prompt, hook port),
  License & Updates (trial status, activate/deactivate, Sparkle, version).
- **Licensing:** 7-day trial, activation gate in the notch, license proxy with master key, offline Ed25519 receipts.
- **Live Activities** (Phase 6): battery / charging pills and card, Bluetooth device toasts with battery levels,
  Downloads watcher with drag-out, AirDrop and add-to-tray.
- **Quick utilities** (Phase 6): Pomodoro with countdown pill and chime, To-Dos (JSON), Clipboard history
  (memory only, respects macOS paste privacy), Camera Mirror (AVCaptureSession, camera picker).
- **Media** (Phase 3): Music + Spotify Now Playing, artwork with dynamic color extraction and ambient glow,
  scrub bar, transport controls, output device picker, bars/wave visualizer, collapsed live pill.
- **File Tray** (Phase 3): drop zone (files, images, text, links), thumbnails + size badges, drag out,
  AirDrop, zip, remove/clear, persistence across launches, drag-a-file-to-open-the-notch.
- **AI Chat** (Phase 4): Claude (Opus/Sonnet/Haiku 5.5), Gemini, custom OpenAI-compatible endpoint; streaming
  Markdown with highlighted code + copy buttons; thinking summaries; history + new chat; attachments (files,
  ⌘V, screen selection, File Tray); ⌥Space focused-input shortcut; refusal fallbacks.
- **System monitor** (added 2026-11-26): CPU (per core, E/P clusters, frequencies), GPU (%, MHz, W), memory
  (used, swap, pressure), power, thermal, 2-minute sparklines; IOReport without root.
- **Agent Hooks** (Phase 5): 127.0.0.1 hook server (Network.framework), one-click Claude Code **and Codex** hook
  installer / remover / updater, approval cards (command, diff, file, MCP JSON) with Approve / Deny / Always Allow and a
  queue, 2-minute hand-back, terminal-answer detection, collapsed "Approve?" pill, finished chime + pulse,
  approve shortcut, test request.
- **Calendar** (Phase 3): EventKit, upcoming events with Join buttons, meeting-link parser
  (Zoom, Meet, Teams, Webex), "In 12m: …" collapsed banner.
- **World Clock** (Phase 7): analog faces per city (day / night look), offsets, cities in Settings → Modules.
- **Usage** (Phase 7): tokens and cost for AI Chat (real), Claude Code and Codex (estimated at list prices);
  by-model breakdown; plan limits (Claude Code live via status line once connected, Codex from its logs);
  MCP servers; a usage line under the Agent Hooks queue; all customizable in Settings → AI & Agents → Usage.
- **Terminal** (Phase 7): real terminal (SwiftTerm 1.10.1, login shell in a PTY), New Session.
- **Lyrics** (Phase 7): LRCLIB time-synced line under the collapsed notch, Bluetooth-delay compensated.
- **Colors:** visualizer accent (+ Match Album Art) and System Monitor color, same palette.
- **Agent activity** (2026-11-28): live Progress / Conversation / Compact views of Claude Code and Codex sessions,
  permission modes for new sessions + switch-on-approve, global ⌘↩ while a card shows, approval keeps the notch open.
- **Stickies** (2026-11-28): saved notes in a trackpad / mouse carousel, six colors, undo delete.
- **Calendar month grid** (2026-11-28): optional List + month layout.
- **Workspace awareness** (2026-11-28): Space switches / Mission Control close the notch until a fresh hover.

### Still needed (from the spec)
- Media fallback for browsers/system audio (`mediaremote-adapter`), real audio-level visualizer (optional).
- Reminders (EventKit) alongside Calendar.
- Multi-item drag-out from the tray.
- Release: Developer ID signing, notarization, DMG, production license keys, Stripe mode in the license server,
  deployed proxy, Sparkle appcast, app icon, website (all planned in `distribution.md`).

---

## 7. Project layout

```
NotchDeck/                     app sources (synchronized folder)
  App/                         entry point, AppDelegate (menu bar), DependencyContainer
  Core/Windowing/              NotchPanel, NotchGeometry, panel + multi-screen controllers, WorkspaceTransitionMonitor
  Core/Theme/                  ThemeEngine, NotchMaskShape, Frosted Glass bridge
  Core/Licensing/              LicenseManager, receipts, API client, Keychain, hardware ID
  Core/Persistence/            SettingsStore, preference types, API keys, launch at login
  Core/Shortcuts/              global shortcuts
  Core/Updates/                Sparkle wrapper
  Core/Windowing/LiveActivity…  which live activity owns the collapsed pill
  Modules/MediaPlayer/         AppleScript bridge, Music/Spotify providers, NowPlayingStore, views
  Modules/FileTray/            FileTrayStore (bookmarks, staging, zip, AirDrop), views
  Modules/CalendarReminders/   CalendarStore (EventKit), MeetingLinkParser, views
  Modules/AIChat/              chat clients (Claude, Gemini, OpenAI-compatible), ModelCatalog, views
  Modules/AgentHooks/          loopback HTTP server, hook installer, approval card, sessions + transcripts
                               (AgentSessions), permission modes (AgentPermissionModes), views
  Modules/SystemMonitor/       sampler (host stats, IOKit, IOReport), store, views (4 overview styles)
  Modules/LiveActivities/      toast center, battery / Bluetooth / Downloads monitors, store, view
  Modules/QuickUtilities/      Pomodoro, To-Dos, Clipboard, Camera Mirror, Stickies (store + view each)
  Modules/WorldClock/          city model + catalog, analog clock view
  Modules/Usage/               pricing table, Claude Code / Codex log readers, scanner + store, views
  Modules/CommandRunner/       Terminal tab (SwiftTerm session + view; folder name kept from the old runner)
  UI/                          notch root view, components, Settings panes
NotchDeckTests/                Swift Testing suites + fixtures
Config/                        xcconfig, Info.plist template, entitlements
Server/license-proxy/          Cloudflare Worker + local dev server
Scripts/                       license-keygen.swift, install-local.sh (optimized build → /Applications)
distribution.md, business-and-taxes.md   local-only planning notes (git-ignored)
```

---

## 8. Next steps

**Public release** (when the user decides; full plan in `distribution.md`):
1. User: Apple Developer Program, Developer ID certificate, notarytool credentials; decisions (bundle ID,
   price, Macs per license, refund policy, per-session permissions default, app icon).
2. Claude: release config (team, signing, version, Release-only defaults), `Scripts/release.sh` (archive →
   sign → notarize → DMG → Sparkle appcast), Stripe mode in the license server + D1 schema + email + tests,
   website / legal drafts.
3. User: Stripe (test mode first), Cloudflare (`wrangler login`, D1, secrets, deploy), email provider, domain.
4. Launch checklist (`distribution.md` Part 9): clean-Mac test, live purchase + refund, update 1.0.0 → 1.0.1.

**Hands-on checks for the 2026-11-28 round** (run `./Scripts/install-local.sh` first; it's already installed once):
1. Open the notch, then swipe up with three fingers (Mission Control) / Control-arrow to another Space: it closes
   and only reopens after moving away and hovering again. Mission Control needs Settings → General → Behavior →
   *Mission Control* → Allow Accessibility (re-allow after each rebuild; ad-hoc builds look new to macOS).
2. Start a Claude Code task that asks permission: the card stays while you click elsewhere / switch Spaces; click
   into the terminal and press ⌘↩ (approves). Try ⋯ → "Allow, then switch this session to Edit automatically".
3. Agents tab: the three style buttons; Progress shows steps + "Thinking…" + the last message; shield menu sets
   the start mode (check `~/.claude/settings.json` / `~/.codex/config.toml`). Codex: trust the new hooks (`/hooks`).
4. Stickies tab: +, type, colors, trackpad swipe both directions, mouse wheel, delete + Undo, relaunch keeps notes.
5. Settings → Modules → Calendar → Layout → List + month calendar; click days, ‹ ›.
6. Usage: opening the notch doesn't rescan; clicking the Usage tab does; plan % matches Claude Code's `/usage`.

**Hands-on checks still open from before** (see §0): Terminal, camera light, Bluetooth pill, API key rows, System
Monitor color, System tab pulse.

**Feature ideas not built** (from the spec or discussion):
- Media fallback for browsers / system audio (`mediaremote-adapter`), real audio-level visualizer.
- Reminders (EventKit) alongside Calendar; multi-item drag-out from the tray.
- World Clock and Usage polish (the user said they'd review them later).
- Optional: online license re-validation (so refunds deactivate Macs), crash reporting.

**Already confirmed by the user** (no action): media + Join, File Tray drop, Calendar, Claude chat, Claude Code
approvals (Codex believed working), System tab styles and height, collapse behavior, hover close delay,
lyrics sync, visualizer accent, usage settings layout.

---

## 9. Log

- **2026-12-05 (later) — no gap during Space switches.** User: the notch disappears for ~1 s on a swipe / Mission
  Control. That's macOS hiding all-Spaces windows during the animation; added `NotchWindowSpace` (private CGS space,
  runtime-checked, setting to turn off). Verified window stacking stays the same with an off-screen experiment.
  290 tests.

- **2026-12-05 — polish round.** User report: tab switches made the notch twitch (window resizes → fixed-size
  window with pointer-based click-through); Space swipes closed the notch a second late (now it stays open when
  the pointer is on it); unreadable menu / text-field text in Light mode (dark appearance); AirPods listed three
  times and lingering (merge + prune); terminal paste invisible (reverse-video rewrite); IDE context shown as a
  prompt (stripped); Stickies paste + scroll direction; new *Notch position* setting; card collapse made smoother
  (no resize, collapse starts first). Checked off-screen renders of the moved notch. 288 tests.

- **2026-11-28 (evening) — live usage + smooth collapse.** User's /usage: session 12%, week 79%. Built the opt-in
  live reader (Claude Code's keychain sign-in → `/api/oauth/usage`, approved by the user) and turned it on for
  them. Collapse after answering by keyboard stuttered / sometimes needed a click: the card took keyboard focus,
  and handing it back hid + re-showed the panel mid-animation; now the keys are system-wide while the card shows,
  the card never takes focus, and the notch waits for a fresh hover after the last answer. Blank test requests
  confirmed Allow / Always / Deny round trips. 273 tests.

- **2026-11-28 (later) — follow-ups.** Dropdowns in the notch no longer close it (NSMenu tracking). Calendar:
  Today button, "SAT NOV 28", no week number. Card key hints. Requests answered in VS Code's dialog close the card
  (hooks + transcript watcher). Usage rechecked: the status line never fires in the VS Code extension, and Claude
  Code's saved copy is only refreshed by /usage or hitting a limit, so stale numbers are now labeled "last known";
  a live source needs the user's decision. 267 tests.

- **2026-11-28 — `bugs_to_fix.md` round.** Six items from the user (asked clarifying questions first; the user sent
  Notchnook screenshots of its Agents "Progress" view and calendar). Built: workspace-aware collapse (Spaces via
  NSWorkspace; Mission Control via the Dock's AX notifications when Accessibility is granted, since there's no
  public API) with a fresh-hover rule; approval priority (hold open, global ⌘↩ / ⌘⇧↩ while visible, focus re-taken)
  and permission modes for both agents (names and config values verified in the installed Claude Code 2.1.266
  binary and Codex 0.171 CLI); live sessions from five new activity hooks + transcript tails, with Progress /
  Conversation / Compact styles (checked with off-screen renders); Stickies module; optional month grid in Calendar;
  Usage without polling + persisted live plan. Plan % root cause: the status line had never been connected, so the
  stale `~/.claude.json` cache was shown; connected it for the user (statusLine entry in `~/.claude/settings.json`,
  backup first; the app writes the script with the current port / token at launch). Also stopped unit tests from
  touching the real agent configs. 260 tests.

- **2026-11-27 — Personal build keeps the master license.** The `/Applications` copy is a Release build with no
  license public key, so it couldn't verify any activation and showed the trial. Also found that this Mac had **no
  activation at all**: the trial restarted 2026-11-26 18:00, when the Keychain bug (fixed that day) deleted the
  vault that held both API keys and the master-key activation. `install-local.sh` now builds with the DEV public
  key + local DEV server URL; re-activate once with the master key (dev server running), then it's offline.

- **2026-11-27 — Tester builds.** Trial length is now a build setting (`TRIAL_DAYS` in `Config/NotchDeck.xcconfig`,
  default 7, read from `NDTrialDays`, clamped 1–365). `Scripts/package-for-testers.sh` makes a universal,
  90-day-trial zip with an instructions note into `TestTrial/` (git-ignored by the user) for friends to try
  without building. Verified the unzipped app (signature, x86_64 + arm64, 90 days, Sparkle symlinks). 230 tests.

- **2026-11-26 — install-local.sh fix.** First run failed with `DEST…: unbound variable`: macOS's bash 3.2 reads
  non-ASCII text right after a bare `$NAME` as part of the name. Variables are now `${NAME}`, messages ASCII, and
  the build targets this Mac's architecture (no "multiple matching destinations" warning). Verified: installs to
  /Applications and launches.
- **2026-11-26 — Paused.** Added `Scripts/install-local.sh` (optimized build into /Applications for personal
  use). Moved `distribution.md` out of git history (it had never been pushed) and git-ignored it together with
  the new `business-and-taxes.md` (California sole-proprietor setup, income / self-employment / CA tax,
  estimated payments, sales tax via Stripe Managed Payments). Rewrote §0 / §8 as a handoff for the next session.

- **2026-11-26 — Distribution plan.** LemonSqueezy is shutting down (sign-ups closed 2026-11-16, payments stop
  2027-03-31); the user will sell through Stripe (one-time payments). Wrote `distribution.md`: Apple Developer ID
  + notarization, Stripe Payment Link with Managed Payments, license server Stripe mode (D1 database, webhook,
  emailed keys, activation limit, refund handling), email, Sparkle keys / appcast, release steps, website,
  launch checklist, secrets table, and alternatives with built-in license keys (Polar, Dodo Payments, Creem,
  FastSpring, Gumroad). The server's LemonSqueezy mode needs replacing before release (not done yet).

- **2026-11-26 — CPU pass.** Visualizer moved to Core Animation keyframes (Release, collapsed with music:
  CPU 10–13 % → 4–6 %, wakeups ~1,000/s → ~340/s). Found that ad-hoc Release builds don't launch (Sparkle
  library validation). Agent-hook server tests wait longer / retry ports (were flaky under load). 229 tests.

- **2026-11-26 — Live Claude Code plan usage; System Monitor color.** The plan % was wrong (19 % vs ~85 % / ~38 %):
  it came from Claude Code's occasionally-refreshed cache. Added the documented live source (status line
  snapshot → NotchDeck, opt-in Connect button, wraps / restores an existing status line). System Monitor color
  picker using the visualizer palette. 226 tests.

- **2026-11-26 — Usage: Claude Code plan limits + customization; settings reorganized.** Claude Code 5-hour /
  weekly plan usage from Claude Code's own cache; Usage display preferences; Usage settings and prices moved
  to AI & Agents (all AI / API / agent settings now live there). API key rows: provider name on the left, the
  "saved / paste to replace" hint inside the field (a Form turned the field's title into a stray label), green
  check when a key is saved. Compact Agent Hooks usage line. 220 tests.

- **2026-11-26 — Visualizer accent color.** The accent color was only used when the track had no album art,
  i.e. never while music played (the artwork palette always won). The chosen accent now always colors the
  visualizer (wings and Media tab); a new first option, **Match Album Art**, keeps the artwork-palette look.
  217 tests.

- **2026-11-26 — Crash with AirPods connected + lyric timing.** IOBluetooth posts connect / disconnect on a
  background queue; the main-actor `@objc` handlers tripped Swift 6's executor check and NotchDeck crashed on
  every launch while a Bluetooth device was connected. Handlers are now `nonisolated` and hop to main.
  Lyric timing: off-by-one-line redraw rounding, late position timestamps, and Bluetooth output delay fixed;
  Timing nudge setting. 216 tests.

- **2026-11-26 — Terminal focus, New Session, look; camera stop.** Terminal keeps keyboard focus between commands
  (focus restoration) and gets it when its tab is clicked; New Session button; chat-matching font and
  background. Camera stops immediately when leaving Mirror. 212 tests.

- **2026-11-26 — Lag / glass / lyrics / terminal fixes.** User reported lag, a pulsing background, glass ↔ black
  flipping when switching apps, wide lyrics, and an unreliable command runner. Fixed: black only for the bare
  idle notch (fade, no hidden blur), material set only on change, lyrics keep the notch width, usage scanning
  made cheap (pre-filter, timestamp parser, caches), lyric redraws scheduled. Command Runner replaced by a real
  terminal (SwiftTerm 1.10.1, login shell in a PTY). 210 tests. Collapsed CPU ≈ 9.5 %.

- **2026-11-26 — Phase 7 built.** World Clock, Usage tracker (AI Chat usage from API responses; Claude Code and
  Codex from local logs; plan limits; MCP servers; strip in Agent Hooks), Command Runner (one-shot login
  shell, cd / clear built-ins, Stop), synced lyrics (LRCLIB, off by default; collapsed notch grows one line),
  scrollable tab strip. Pricing table from Anthropic's pricing page. Menu bar drawer dropped (macOS 27 has its own
  hidden-items button; hidden items aren't exposed). 210 tests.

- **2026-11-26 — Hover close delay.** New Settings → General slider (0–500 ms, default 200 ms; max lowered from 1000 ms at the user’s request) replacing the
  fixed 220 ms pointer-exit grace. 183 tests.

- **2026-11-26 — Keychain fix.** Saved API keys / license record no longer vanish every other launch (the
  data-protection migration deleted the login item after falling back to it). Real-keychain regression
  tests added. 180 tests.

- **2026-11-26 — Collapse + shortcut-hint fixes.** Pointer-exit collapse no longer blocked by leftover keyboard
  focus (only unsent text holds it open); module-shortcut holds end when another tab is clicked; the chat's
  shortcut hint shows the recorded shortcut live. New controller-level collapse tests, run off screen. 177 tests.

- **2026-11-26 — Phase 6 committed** after the user's initial review; minor adjustments to follow.
- **2026-11-26 — Phase 6 built.** Live Activities (IOPowerSources battery pills + card with watts / health,
  IOBluetooth connection toasts with AirPods / HID battery levels, kqueue Downloads watcher with drag-out,
  AirDrop, add-to-tray), Pomodoro (persisted state, countdown pill, chime, auto-start options), To-Dos (JSON),
  Clipboard (memory-only, `accessBehavior`-aware, concealed types skipped), Camera Mirror (AVCaptureSession,
  camera picker). New toast system for short pills; Pomodoro sits between urgent meetings and music. Camera
  entitlement + usage strings; Bluetooth and Downloads added to per-session resets. Settings → Modules is now
  scrollable with Live Activities / Pomodoro / Clipboard groups. 167 tests.
- **2026-11-26 — System monitor committed.** User kept all four overview styles.

- **2026-11-25 — Phase 1.** Xcode project (hand-written, objectVersion 77), notch window shell, both themes,
  geometry unit tests using real 14" MacBook Pro values (notch 185×32 pt at x 663.5–848.5).
- **2026-11-25 — Phase 2.** Settings window + 6 panes, KeyboardShortcuts 3.1.0, Sparkle 2.10.1, trial +
  licensing, license proxy (LemonSqueezy + mock) with master key, 43 tests including a live proxy round trip.
- **2026-11-25 — Phase 3.** Media (Music/Spotify via AppleScript, artwork palette, scrub, output devices,
  visualizer), File Tray (bookmarks + staging, drag in/out, AirDrop, ditto zip, drag-to-open), Calendar
  (EventKit, meeting links, banner), collapsed live-activity wings, interactive module tabs, hardened-runtime
  entitlements. 69 tests. Tests caught two real tray bugs before shipping (duplicate drops in one gesture;
  single-file zips not actually zipped / nested in their parent folder).
- **2026-11-25 — Phase 3 fixes from hands-on testing.** Media + Join confirmed working by the user (Spotify,
  Music, Zoom). Fixed: drops onto the notch weren't received (target moved to the whole silhouette; panel
  accepts drags while collapsed; more reliable file-URL loading). Calendar: per-calendar selection, range
  picker, all-day events, day-grouped scrolling list, 5-minute remote re-sync + wake + manual refresh,
  unique IDs for recurring occurrences. 77 tests (incl. real NSItemProvider drops).
- **2026-11-26 — System monitor styles.** User liked the fitted height and the E/P core bars, not the
  CPU/GPU/memory tiles. Refresh picker moved off the notch into Settings only; added 250 ms (1 s default);
  added four switchable styles for the top three components (Cards, Meter rows, Area graphs, Minimal) in
  Settings → Modules → System Monitor. Core bars and power row untouched. 143 tests.
- **2026-11-26 — System monitor feedback.** User asked for a configurable refresh rate and no empty space below
  the monitor. Added the 500 ms / 1 s / 2 s / 5 s setting (time-based sparkline history) and a content-fitted
  layout that measures the tab (window 428 → 355 pt on this Mac). 143 tests.
- **2026-11-26 — System monitor.** New System tab requested by the user (asitop / macmon style). Probed this M4
  first: device-tree core layout, IOKit GPU stats, IOReport channels and `pmgr` frequency tables all readable
  without root; CPU energy reads 0 here, so CPU watts show "—". Live readings matched the machine's state.
  139 tests, including a live sampling test. Phase 5 committed (`c73158e`).
- **2026-11-26 — Codex support.** User asked for Codex alongside Claude Code. Codex hooks (checked against
  OpenAI's current Codex hooks docs) mirror Claude Code's events and decision schema but only run commands, so
  NotchDeck installs a `curl` command hook in `~/.codex/hooks.json`. Generalized installer (`HookAgent`), per-agent
  status/rows, agent names on cards, Codex previews (argv commands, `apply_patch`). 134 tests, including running
  the installed curl command end to end and with NotchDeck away. Keys confirmed working by the user.
- **2026-11-26 — Phase 5 fix.** Card keys didn't work (the panel never had keyboard focus). The card now takes
  focus on appearing (non-activating) and NotchDeck routes Esc / ⌘↩ / ⌘⇧↩ itself. Confirmed in the log:
  "keyboard focus: notch" with VS Code still frontmost. The hook is installed and live: real Claude Code
  requests are reaching the notch.
- **2026-11-26 — Phase 5 built.** Claude Code agent hooks via the `http` hook type (checked against the
  current Claude Code hooks reference: PermissionRequest decision schema, Stop input, HTTP response semantics).
  Local loopback HTTP server, installer, approval cards, queue, hand-back, chime/pulse. Default port moved to
  47823 after finding Cisco AnyConnect on 49152. 128 tests incl. end-to-end runs through the real server;
  live checks: 403 without token, unreachable from LAN, Stop → chime.
- **2026-11-25 — Phase 4 feedback round.** User confirmed Claude chat works. Added live model lists per
  provider (14 Claude / 25 Gemini models on this account) + hand-added IDs, per-model request shaping,
  shortcut recorder in the AI pane with press-again-to-close. Keychain reworked after the user reported
  repeated "confidential information" prompts: one cached item, data protection keychain when signed.
  112 tests.
- **2026-11-25 — Phase 4 built.** AI Chat module (Claude/Gemini/custom clients over raw HTTP SSE, Markdown +
  highlighter, attachments incl. screen capture, history, tall layout, keyboard focus in the non-activating
  panel, ⌥Space). Claude API details checked against the bundled Claude API reference (model IDs, version
  header, streaming events, refusal fallbacks). 103 tests incl. a mock-client streaming loop.
- **2026-11-25 — Phase 3 confirmed.** Media (Spotify + Music, incl. per-session Automation prompt), File Tray
  drop, and Calendar all confirmed working by the user. Committed.
- **2026-11-25 — Drop rebuild + per-session permissions.** User: drop still not working; wants permissions
  only while NotchDeck runs. Drop moved to a native AppKit destination + polled drag detection + lower
  expanded level. Per-session permissions via `tccutil reset` at launch/quit (setting, default on).
  Found and fixed the Automation auto-deny (3 s script timeout expiring during the consent prompt).
  79 tests (pasteboard-driven drops).
