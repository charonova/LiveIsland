# AGENTS.md

Guidance for AI coding agents working on LiveIsland.

## What this is

LiveIsland is a macOS app (Swift, SwiftUI + AppKit, no package dependencies) that turns the notch into a Dynamic Island: now playing from any app, Claude Code and Codex sessions with their usage limits, calls, microphone and camera, AirPods and battery, timers and calendar. Its promises: **stay out of the way** (clicks pass through, nothing steals focus), **cost almost no CPU when closed**, **never lose or leak the user's data**.

## Layout

| Path | Responsibility |
|---|---|
| `Sources/LiveIslandCore/` | Testable logic with no UI: `JSONLScanner` (fast line and key scanning), `ClaudeTranscript`, `CodexRollout`, `UsageLedger` (incremental token ledger), `ClaudeLimits` (status line percentages), `ClaudeAccounts` (identities, per-account limits, the accounts list shown, claude-swap's accounts JSON), `ClaudeSwap` (claude-swap's `auto` events, settings, versions, typed commands), `CodexSwap` (ccswap's Codex accounts and usage, its `auto` checks, typed commands kept to Codex), `CodexAccounts` (who a Codex login belongs to, ChatGPT plans), `NowPlaying`, `AudioLevels` (the waveform's bands), `Ordering` (the tab order), `Updates` (versions, GitHub's release answer), `IslandActivity` (priorities, timers), `IslandMoments` (brief opens, limit back, runs-out forecast), `Format`, `TaskTime`, `Spoken` (VoiceOver words, counted phrases), agent models. Also: `UsageCost`/`UsageReport` (estimated cost, daily history), `CodexUsageLedger`, `MeetingLink`, `Links` (checked `liveisland://` values), `ProcessSupport` (script quoting, restart backoff, LiveIsland's own `auto` loops), `AutoLoop`, `SwitcherOutput`, `Diagnostics`, `PlayerScript` (scripts that can't launch a player), `AudioRouting`, `Devices` (call debounce, headphones), `ScreenPresence`, `DisplayChoice` (which display the island lives on), `IslandPlacement` (where it was dragged, as a fraction of the display), `IslandBehavior`, `IdleEnergy`, `AgentWatching`, `AgentAlerts`, `HotKeyShortcut`, `TimerLength`, `Lyrics` (LRC parsing, the current line, when the next starts), `LRCLib` (the lookup's URLs, best match, cache entries), `LyricsPanel` (Sing With Me's presets, frames under the notch, resizing, hover buttons and header away from the camera, text size and lines shown, offset), `LyricsAppearance` (the card's whole look in one saved value, with defaults, clamping, and old blur and opacity values migrated to glass and tint), `LyricsVisibility` (a song without words hides the card without closing it) |
| `Sources/LiveIsland/Accounts/` | Accounts: `ClaudeSwap` (`ClaudeSwapController`: installing, updating and running claude-swap, its accounts, settings, `auto` loop and console), `AccountsMonitor` (the active account and limits per account, for Claude Code and Codex), `CodexSwap` (`CodexSwapController`: the same for ccswap, Codex only), `ClaudeLogins` (who Claude Code is logged in as), `CodexLogins` (who Codex is logged in as), `ClaudeCLI` (finding `claude`, the shell's PATH), `PythonTools` (finding uv, pipx or Homebrew to install claude-swap and ccswap) |
| `Sources/LiveIsland/Providers/` | Live sources: `NowPlayingProvider` (media adapter), `ScriptedPlayers` (Spotify, Music), `OutputVolume`, `AudioLevelMeter` (the waveform's listen-only audio tap), `AgentMonitor` (FSEvents + worker queue), `SessionHosts` (which app runs each agent, and jumping there), `SystemMonitor` (mic, camera, calls, battery, Bluetooth), `MicrophoneMute`, `ScreenWatcher` (sleep, lock, displays off), `CalendarProvider` |
| `Sources/LiveIsland/Lyrics/` | Sing With Me: `SingWithMe` (settings, the song's lyrics, the one-shot line timer), `LyricsProvider` (LRCLIB and the disk cache), `LyricsWindow` (its own non-activating panel: presets, resizing, moving, Escape), `LyricsView` (the Spotify-style lyrics), `LyricsCard` (the Media tab's card); the card, its buttons and its tuning panel are Liquid Glass on macOS 26 (`lyricsGlass` in `Island/Glass.swift`), an `NSVisualEffectView` before it, `LyricsTuningView` (the card's live sliders, in a child panel that never takes the keyboard); its settings are `Settings/SingWithMeSettings` (with a live preview) |
| `Sources/LiveIsland/App/` | `IslandModel` (all state, settings, what wins the notch), app entry, `liveisland://` links |
| `Sources/LiveIsland/Island/` | The panel window, compact and expanded island views, `AccountsPage` (the Accounts tab), `LevelBars` (the waveform's bars), glass helpers, `YBZ` (the YBZ Design System's colour, type, radius, spacing and timing roles, and its components on Liquid Glass), `Motion` (Reduce Motion), `WelcomeHint` (first launch) |
| `Sources/LiveIsland/Settings/` | Settings window (`AccountsSettings`: one Accounts page for claude-swap and ccswap, with Accounts, Automatic and Console tabs), `Diagnostics` (the Accounts page's card), and the menu bar panel |
| `Sources/LiveIsland/Support/` | Process running, login item, artwork colors, Claude Code status line setup, `Updater` (Software Update), `HotKey` (the global shortcut, `IslandShortcut`), `AppleScriptQueue` (the one queue every AppleScript runs on), `AgentNotifier` (opt-in notifications), `FocusStatus` |
| `ThirdParty/mediaremote-adapter/` | Vendored now-playing adapter (BSD-3-Clause, see `UPSTREAM_COMMIT`); keep its license |
| `Tests/LiveIslandCoreTests/` | Swift Testing suites for `LiveIslandCore`; `RealDataBenchmark` is opt-in |
| `demo/` | README media (see "Demo media" below) |

## Build and verify

```bash
./scripts/TEST.sh                 # all tests (adds the Testing plugin path on Command Line Tools)
./scripts/BUILD.sh                # → build/LiveIsland.app, installed over the copy in /Applications and opened (INSTALL=0: build only)
pkill -x LiveIsland; open build/LiveIsland.app
open "liveisland://open"          # open the island without the mouse
/usr/bin/log show --last 5m --predicate 'subsystem == "com.aissam.liveisland"'
LIVEISLAND_REAL_DATA=1 ./scripts/TEST.sh -c release --filter RealData   # time a read of the real transcripts
./scripts/RELEASE.sh              # → dist/LiveIsland.zip (Apple silicon + Intel, macOS 14+) and its SHA-256
```

Releases: bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, run `./scripts/RELEASE.sh`, and attach `dist/LiveIsland.zip` to a GitHub release under exactly that name (the README's install command downloads `releases/latest/download/LiveIsland.zip`). With `LIVEISLAND_IDENTITY` (a Developer ID) and `LIVEISLAND_NOTARY_PROFILE` set, the script also signs for distribution and notarizes. Check that both binaries say `macOS 14.0+`: CMake would otherwise stamp the adapter with the SDK's version, and older Macs couldn't load it.

Measure CPU as CPU time over a minute, not `ps %cpu` (a decaying average that overstates bursts):

```bash
P=$(pgrep -x LiveIsland); ps -o time= -p $P; sleep 60; ps -o time= -p $P
```

Every change to `LiveIslandCore` needs tests, with fixtures shaped like real transcript lines (`Tests/LiveIslandCoreTests/Fixtures.swift`).

## Hard rules

- **No SwiftUI `@State`/`@Entry`**: they're macros whose plugin ships only with Xcode. Keep view state in `IslandModel` (`@Published`) or another `ObservableObject`.
- **Idle must be nearly free.** No `TimelineView(.animation)` or other per-frame work; use Core Animation-driven views (`ProgressView`, symbol effects) and `TimelineView(.periodic)` at 1 s or slower. Heavy work goes on the agent worker queue, never the main thread. The global mouse monitor must return early when the pointer is far from the notch.
- **Transcripts can be gigabytes.** Never re-read whole files: `UsageLedger` keeps byte offsets per file (and notices replaced or truncated files). Read only the tail of a session for its state.
- **Never script an app that isn't running**: AppleScript would launch it. The only exception is the user tapping an idle player's icon.
- **Don't block the main thread on the system**: use the asynchronous `NSWorkspace.open(_:withApplicationAt:configuration:)`, not `open(_:)`, which can wait seconds on a sandbox check.
- **Don't change the user's Claude Code setup on your own.** The status line lines are added only when the user clicks the button, after a backup.
- **Hardened runtime needs entitlements for privacy prompts** (`Resources/LiveIsland.entitlements`): without `com.apple.security.personal-information.calendars` or `com.apple.security.automation.apple-events`, macOS silently denies instead of asking. Add the entitlement and the `Info.plist` usage string together.
- **Claude logins stay with claude-swap.** LiveIsland never reads, copies or writes a Claude login: claude-swap (`cswap`) holds them and switches. Run it directly (never through a shell), with `NO_COLOR` and `PYTHONUNBUFFERED` so `auto --json` events arrive as they happen; read its JSON, and keep unknown event kinds. Automatic switching stays off until the user turns it on; LiveIsland runs `cswap auto --json` while it's on and restarts it with backoff if it stops. Every command goes to the console with its output; background refreshes only when they fail. Never print a token; tests use made-up values only. Test with a stand-in via `LIVEISLAND_CSWAP`, not real accounts. Numbers land on an account only from a session started after the latest switch, or when they match that account's reset times: sessions keep the login they started with.
- **Codex logins stay with ccswap, and ccswap stays away from claude-swap.** ccswap (errhythm/ccswap) is a claude-swap fork that keeps its data where claude-swap does on a Mac (`~/.claude-swap-backup`) and migrates it. Always run it with `HOME` set to `~/Library/Application Support/LiveIsland/ccswap` and `CODEX_HOME` to Codex's real folder, and only its `codex` and `config` commands (`CodexSwapCommand.arguments`); install and update it with `uv tool install|upgrade ccswap` (the real home), never `ccswap upgrade`. Its Codex settings are its own. A replaced `auto` loop can end after its successor started: compare the process, so the successor is never forgotten. Test with a stand-in via `LIVEISLAND_CCSWAP` and a scratch `CODEX_HOME`. Never print a token.
- **The waveform only listens.** Its Core Audio tap is unmuted and its private aggregate device outputs silence, so the sound is never changed. It runs only while something plays and bars are on screen, and stops 4 s after. Levels go straight to the bars' Core Animation layers 30 times a second, never through SwiftUI state. Ad-hoc builds change signature, so macOS asks for system audio recording again after each rebuild.
- **Updates install only on the person's tap.** `Updater` checks GitHub at most once a day, and only if allowed; it installs only from Settings' Update Now (`liveisland://update/install` only checks and opens Software Update: any web page can open a link). A download must match its `.sha256`, be `com.aissam.liveisland` at the promised version and pass `codesign --verify` before it replaces the app, and the old app stays until the new one is in place. Every release must attach `LiveIsland.zip` and `LiveIsland.zip.sha256`.
- **Nothing goes under the camera.** The notch hides whatever is drawn behind it, and on a scaled display it can be 250 points wide. In the open island the tabs and the status each get only the room beside the notch, and the tabs fall back to icons only when the selected one's name wouldn't fit. Check a header change with the notch's edges drawn on a window capture (`NSScreen.auxiliaryTopLeftArea`/`auxiliaryTopRightArea`), since captures show what the camera hides.
- **The window never resizes.** The panel is a fixed transparent canvas; the island's shape animates inside it, and clicks pass through everywhere outside the island.
- **Sing With Me is the only feature that talks to a third party**: off until the person turns it on; sends only title, artist, album and length to LRCLIB (with a generic User-Agent); caches every answer, misses too, in `~/Library/Application Support/LiveIsland/lyrics`; asks only while a song plays and the card or the window is on screen, never on a timer. The line moves on one timer set to the next line's start, re-planned on each player update; the Spotify-style fill is one Core Animation sweep per line (`LyricsFill`), never per-frame SwiftUI. It's a small card under the notch by default and never covers the menu bar unless dragged there. Its window is its own panel (never the island's), takes clicks only inside its frame, never becomes key, and keeps its header's controls beside the notch or below it. Tests use fixtures, never lrclib.net.
- No new third-party dependencies.

## Demo media

`demo/` holds the README's screenshots, captured from LiveIsland's own window (below) with **example data, never the user's**: start the app with stand-ins, `open --env LIVEISLAND_CSWAP=<fake cswap> --env LIVEISLAND_CCSWAP=<fake ccswap> --env LIVEISLAND_AGENT_HOME=<folder with .claude/projects, .codex/sessions and .claude/liveisland-limits.json> build/LiveIsland.app`. The stand-ins print JSON shaped like the real tools' (example.com accounts); the session files must be compact JSON (no space after `:`), as Claude Code and Codex write it, or the line scanner won't match. Legacy-login banners hide while a stand-in runs. Quit and reopen normally afterwards, and put back the Settings window's frame (`NSWindow Frame LiveIslandSettings`). The waveform only moves while music plays, so capture the Media page with a song playing (ask first: that plays sound); ad-hoc rebuilds make macOS ask for system audio recording again.

For a GIF, record a region with `screencapture -x -v -V <seconds> -R <x,y,w,h> clip.mov` (points, top-left origin), drop the audio, and cut anything private (a terminal with a conversation, files on the desktop). Screen recordings have a variable frame rate, so cut with `trim` + `concat` rather than `select`:

```bash
ffmpeg -i clip.mov -an -filter_complex "[0:v]trim=1:7,setpts=PTS-STARTPTS,fps=12,scale=720:-1:flags=lanczos,split[x][y];\
[x]palettegen=max_colors=192:stats_mode=diff[p];[y][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  -loop 0 demo/clip.gif   # keep it under ~10 MB
```

Screenshots of the running app don't need a recording. Open each page with a link and capture only LiveIsland's window, which keeps its transparency (find the window number with `CGWindowListCopyWindowInfo`, owner "LiveIsland"). Capture within a second of opening: the island closes when the pointer passes over it and leaves. Then crop to the island and blur emails (the Accounts tab, and the account name on Agents):

```bash
open "liveisland://open/accounts"; sleep 0.8; screencapture -x -o -l<window> accounts.png   # accounts/codex for the Codex list
ffmpeg -i accounts.png -vf "crop=1300:640:110:0" cropped.png
B="boxblur=luma_radius=14:luma_power=4:chroma_radius=14:chroma_power=4"   # radius < half the band's height
ffmpeg -i cropped.png -filter_complex "[0:v]format=gbrap,split[base][a];[a]crop=280:36:138:266,${B}[e];\
[base][e]overlay=138:266,format=rgba" demo/island-accounts.png   # one band per email row (108 px apart); ${B}, not $B[..] in zsh
```

Blur email addresses before anything leaves the Mac (the Accounts tab and Settings show them). Blur each email line while the tab is open, and the whole name column while rows re-sort after a switch, so no address slides past mid-animation; find those moments with `select='gt(scene,0.05)'` on the column. Then check the column frame by frame:

```bash
ON="between(t,14.6,31.2)"                     # when the Accounts tab is open
MOVE="between(t,17.3,17.85)+between(t,23.05,23.55)"   # when its rows move
BLUR="boxblur=luma_radius=18:luma_power=3:chroma_radius=9:chroma_power=3"
ffmpeg -i recording.mov -an -filter_complex "[0:v]crop=2200:1430:1398:0,split=3[base][e1][col];\
[e1]crop=306:44:132:203,${BLUR}[b1];[col]crop=306:310:132:164,boxblur=30:3:30:3[bc];\
[base][b1]overlay=132:203:enable='${ON}'[v1];[v1][bc]overlay=132:164:enable='${MOVE}'" clean.mp4   # one band per row
```

## Style

Match the surrounding code: small focused types, doc comments that explain *why*, plain user-facing wording.

The look is the YBZ Design System (`../YBZ-Design-System/DESIGN.md`) on Liquid Glass: draw only with the roles in `Island/YBZ.swift`, never a one-off colour, font size, radius or duration. Black, white and grey only; `#ff3b30` means an error or a limit that has run out, never a warning. The album artwork's colour appears only as a faint glass tint. The island is always dark; Settings and the menu bar panel follow the system appearance. Toggles are YBZ's On | Off segmented control, not switches.
