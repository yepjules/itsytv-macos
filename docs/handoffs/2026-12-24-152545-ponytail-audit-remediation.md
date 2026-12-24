# Handoff: itsytv-macos & itsytv-core Ponytail Audit, Swarm Remediation, PR Merge, and App Rebuild

## Snapshot
- **Platform:** Antigravity
- **Conversation ID:** `cd9951ab-f114-44e9-8243-d9a0bbce3053`
- **Model:** Antigravity active model (Claude/Gemini session host; exact model tag not exposed in session metadata)
- **Workspace:** `/Users/jules/itsytv-macos` (with sibling package repo `/Users/jules/itsytv-core`)
- **Work dates (local, EST):** `2026-12-23` (first substantive step `13:34:06 EST`, last substantive step `15:31:18 EST`)
- **Closeout timestamp (local):** `2026-12-24 15:25:45 EST`
- **Continuity mode:** Durable handoff (task complete)
- **Evidence coverage:** `ledger and transcript` (`session_ledger.py` schema 1, 311 events; full Antigravity `transcript.jsonl`, 432 steps)
- **Intended successor:** Any agent (Antigravity, Claude Code, or Codex) picking up follow-up work on `yepjules/itsytv-macos` or `yepjules/itsytv-core`

## Objective, scope, and authority
- **Objective:** Audit both `itsytv-macos` and its sibling Swift package `itsytv-core` via `/ponytail-audit`, remediate all audit findings (including smaller items) via `/swarm`, verify builds/tests and live Apple TV connectivity, commit/push/open PRs strictly on `origin` (`yepjules/*`), address Codex automated PR review comments, and install the rebuilt Release `Itsytv.app` into `/Applications/Itsytv.app`.
- **Definition of done:**
  1. All audit findings and smaller items remediated and verified across both repos.
  2. Codex automated review findings triaged, fixed, re-verified, and replied to inline.
  3. PRs opened on `origin` (`yepjules/*`) only (zero pushes or PRs to `upstream` = `nickustinov/*`) and merged.
  4. Signed arm64 Release `Itsytv.app` installed in `/Applications/Itsytv.app` and verified working against the local Apple TV.
  5. Closeout Git hygiene complete (local `main` fast-forwarded, merged local branches cleaned up, durable handoff tracked on `origin/main`, conversation renamed and verified).
- **Scope:** `/Users/jules/itsytv-macos` and `/Users/jules/itsytv-core`, plus local Release app installation to `/Applications/Itsytv.app`.
- **Non-goals / out of scope:**
  - Pushing any branch, commit, or PR to `upstream` (`nickustinov/itsytv-macos` or `nickustinov/itsytv-core`).
  - Modifying generated protobuf Swift files under `/Users/jules/itsytv-core/Sources/ItsytvCore/MRP/Proto/Generated/`.
  - Committing or discarding the 1-line `originHash` update in `/Users/jules/itsytv-core/Package.resolved`.
- **Preservation rules & expired authority:**
  - Never push to `upstream` (`nickustinov/*`), never force-push, never add `Co-Authored-By` trailers to commits or PR bodies, and never use destructive discards without fresh user approval.
  - All one-time authorities granted during this session (app rebuild/install to `/Applications`, branch switching/deletion, PR replies) are now **expired**; any future build/install, upstream cherry-pick, or lockfile edit requires fresh user authorization.

## Verified current state

### Live-verified (2026-12-24)
- `/Users/jules/itsytv-macos` is on branch `main` at `c681147` (`Merge pull request #1 from yepjules/fix/ponytail-audit-remediation`), equal to `origin/main`, with a clean working tree (`git status --porcelain` empty).
- `/Users/jules/itsytv-core` is on branch `main` at `0fba4b1` (`Merge pull request #1 from yepjules/fix/ponytail-audit-remediation`), equal to `origin/main`, with only `M Package.resolved` (1-line `originHash` diff from SwiftPM).
- Both PRs are `MERGED` on GitHub and their remote feature branches (`origin/fix/ponytail-audit-remediation`) are already deleted on `origin`:
  - `https://github.com/yepjules/itsytv-macos/pull/1` — `MERGED` `2026-12-23T20:15:15Z` (`c681147`)
  - `https://github.com/yepjules/itsytv-core/pull/1` — `MERGED` `2026-12-23T20:17:40Z` (`0fba4b1`)
- `/Applications/Itsytv.app` exists (timestamp `Dec 23 15:21`), `Identifier=com.itsytv.app`, `TeamIdentifier=7R26X7HWCC`.
- `Itsytv` process is **not currently running** (`pgrep -fl Itsytv` returned nothing at closeout).
- No subagents, swarm workers, or background tasks are running (all stopped after server restart).
- Conversation title renamed via `ConversationService/UpdateConversation` and read back verbatim via `GetConversation`: `2026-12-23 — itsytv — Audit, swarm fixes, PRs merged, app built` (`63/70`).

### Artifact-recorded (from 2026-12-23 session & ledger)
- `itsytv-core`: `swift test` passed **255/255** tests (0 warnings, 0 errors) on commit `3923ab6` (pre-merge tip of PR #1).
- `itsytv-macos`: `itsytv` (direct) and `itsytv-appstore` (`#if APPSTORE`) schemes built cleanly (0 warnings, 0 errors), `itsytvTests` passed **77/77**, and `bash -n scripts/build-release.sh` passed on commit `42739ec` (pre-merge tip of PR #1).
- `/Applications/Itsytv.app` passed `codesign --verify --deep --strict` after Release arm64 installation on `2026-12-23`.
- Live runtime logs on `2026-12-23` confirmed end-to-end connection to `Studio Apple TV` (Companion Link session, touch session, `Profiles: 1`, encrypted AirPlay 2 / `HAPChannel` / `DataStream` MRP tunnel with steady 30s heartbeats, zero errors).
- Codex P2 review comments addressed with inline replies:
  - `https://github.com/yepjules/itsytv-core/pull/1#discussion_r5038076991` (fixed in `3923ab6`)
  - `https://github.com/yepjules/itsytv-macos/pull/1#discussion_r5038081617` (fixed in `42739ec`)

### User-reported (2026-12-23)
- App had stopped working around the v2 upgrade and macOS upgrade; turning Little Snitch networking filter off and restarting the Mac restored Apple TV LAN connectivity ("worked with a restart").

### Unverified
- `swift test` and `xcodebuild test` were not re-run after GitHub created the fast-forwardable merge commits (`0fba4b1`, `c681147`), because those merge commits introduced zero code diffs beyond the already-tested tips `3923ab6` and `42739ec`.
- Codex did not run a second automated review pass after commits `3923ab6` and `42739ec` before PR #1 was merged in each repo.
- Generated protobuf files in `itsytv-core/Sources/ItsytvCore/MRP/Proto/Generated/` were not audited.

## Git state

*(Note: A handoff file cannot contain its own commit hash. Immediately after writing this file, closeout commits and pushes this handoff alone on `itsytv-macos` `main`, then deletes both approved merged local `fix/ponytail-audit-remediation` branches; the final commit hash and post-deletion verification appear in the closeout reply.)*

```markdown
Git closeout: itsytv-macos
- Branch / worktree: main at /Users/jules/itsytv-macos
- Work commits: 373fe23, 42739ec (merged via c681147), pushed
- Pull request: https://github.com/yepjules/itsytv-macos/pull/1 MERGED
- Default branch main: local equals origin at c681147 (prior to handoff commit)
- Handoff: pending commit & push on main (commit hash reported in closeout reply)
- Worktree: kept: main checkout (no separate worktree); local branch fix/ponytail-audit-remediation approved for deletion after handoff push
- Left dirty or untracked: none
- Pending your decision: none
```

```markdown
Git closeout: itsytv-core
- Branch / worktree: main at /Users/jules/itsytv-core
- Work commits: 7027e4f, 3923ab6 (merged via 0fba4b1), pushed
- Pull request: https://github.com/yepjules/itsytv-core/pull/1 MERGED
- Default branch main: local equals origin at 0fba4b1
- Handoff: tracked in sibling workspace /Users/jules/itsytv-macos (docs/handoffs/2026-12-24-152545-ponytail-audit-remediation.md)
- Worktree: kept: main checkout (no separate worktree); local branch fix/ponytail-audit-remediation approved for deletion
- Left dirty or untracked: Package.resolved (this session's swift test updated originHash; left uncommitted per user choice)
- Pending your decision: none
```

## Work completed and in progress

### Completed
- **Full `/ponytail-audit`** of both `/Users/jules/itsytv-macos` (20 findings + 6 smaller items) and `/Users/jules/itsytv-core` (17 findings + 4 smaller items + 1 cross-repo idle AppleScript MRP command drop bug).
- **`itsytv-core` remediation (`7027e4f`, 35 files; `3923ab6`, 2 files; merged in `0fba4b1`):**
  - Crypto & pairing: `PairSetup` M6 Ed25519 signature verification over `AccessoryX || serverID || serverLTPK`; centralized `<16`-byte ChaCha20-Poly1305 guard (`CryptoHelpers.openChaChaPoly`); extracted shared `PairVerifyCore`; removed dead `sessionKey` and `connection` parameter.
  - Codecs: `Int(exactly:)` length checks, overflow-safe `readBytes`, mandatory `0x03` endless terminators, recursion depth cap (64), and non-zero `Data` slice indexing fixes across `OPACK`, `TLV8`, `CompanionFrame`, and `HAPSession`.
  - Transport & concurrency: private serial `DispatchQueue`s with re-entrancy guards across `CompanionConnection`, `AirPlayControlChannel`, `AirPlayMRPTunnel`, `HAPChannel`, `DataStreamChannel`, and `MRPManager`; disconnect on Companion decrypt failure; AirPlay HTTP/RTSP 2xx validation (`Error.httpError`); one-shot connect completions + post-ready `.failed` → `onDisconnect`; `UInt16(exactly:)` port guards; `/feedback` overlap guard; shared `Data.httpHeaderSeparatorRange()`; coalesced event request loop; `MRPManager.beginConnecting()` command queue flushed on `onReady`; bounded untagged `contentItems` (cap 64) preserving active item & adjusting `queueLocation` (`3923ab6`); single binary plist parse; `CoreLog` `@autoclosure`; mute/swipe logs demoted to `.debug`.
  - Discovery & lifecycle: `DeviceDiscovery.resume()` wired into `disconnect()`; 5s→30s retry backoff; Companion reconnect exhaustion exits `.connected`; `startMRPViaTunnel` generation guard on main queue + full `disconnect()` on max retries; `disconnect()` clears `heldButton`, touch, and pairing state; `URLComponents` query encoding for app icons (`Disney+`, `Paramount+`, `A&E`); `BuiltInApps.bundleIDs` derived from `AppIconFetcher.builtInSymbols.keys`.
  - Tests: added 5 new suites (`PairSetupTests`, `AirPlayControlChannelTests`, `DataStreamChannelTests`, `MRPManagerTests`, `AppleTVManagerTests`) and expanded 9 existing suites (255 total tests).
- **`itsytv-macos` remediation (`373fe23`, 46 files; `42739ec`, 1 file; merged in `c681147`):**
  - Split `AppController.swift` (`PairingMenuItem.swift`, `HotkeyRecorderView.swift`, `ItsyhomePromoView.swift`) and `MenuBarView.swift` (`NowPlayingView.swift`, `AppGridView.swift`, `SettingsView.swift`, `RemoteButtons.swift`).
  - Window & focus: `lastAlwaysOnTop` diff guard preventing focus stealing; saved-origin restore on TV switch + `PanelMenuButton` `.onChange(of: deviceID)`; 15s expiring `pendingOpen` with case-insensitive match; panel dismiss on `.pairing`; `withObservationTracking` replacing 0.3s polling timer; shared panel observer teardown; `handleReopen` → `bringPanelHere()`; Escape cancels PIN entry; removed `.siri` blink on `⌘K`; demoted debug `.error` logs.
  - Hotkeys, AppleScript & promos: `ShortcutKeys.relevantModifiers` filter; `@discardableResult Bool` registration with rollback + inline error UI; synchronous AppleScript error on unknown TV (`ConnectTVScriptCommand`); `TogglePlayPauseScriptCommand` calls `pressButton(.playPause)`; `WelcomeWindow` & `IosPromoHelper` `willCloseNotification` cleanup + `KeyableWindow` (avoiding ARC double-release crash); removed dead `ShortcutSettings.unassigned`.
  - UI & cleanup: shared `unpairAppleTV(_:manager:)` across all 4 Unpair buttons; `NowPlayingProgress` 5s seek timeout, track-change reset, `.task` tick, cached artwork `NSImage`, and `.onChange` on `nowPlaying?.elapsedTime` / `timestamp` for paused server-side seeks (`42739ec`); `ComposeAwareTextField` focused-field clear & Foundation `Range(_:in:)`; `RemoteButtonGestureNSView` bounds check & timer cleanup; deleted 20 unused `.proto` files, `btnKeyboard.imageset`, obsolete tvOS 26.5 banner, and deprecated `DesignSystem` tokens; updated `ISSUES.md`; hardened `scripts/build-release.sh`; added `HotkeyStorageTests` and `ScriptCommandHelpersTests`.
- **Connectivity debugging & Release build:** Diagnosed LAN SYN stall (Little Snitch 7.0 + macOS Local Network privacy), rebuilt Release arm64 `Itsytv.app` signed with local Apple Development certificate (`4534F5YJ27`, Team ID `7R26X7HWCC`), installed to `/Applications/Itsytv.app`, and confirmed live Apple TV connection after restart.

### In progress
- None.

### Blocked
- None.

### Needs review
- None (both Codex P2 review findings were fixed and both fork PRs are merged).

### Not started
- Optional future work (not requested): cherry-picking specific bugfixes onto clean branches if Jules ever decides to contribute selected fixes upstream to `nickustinov/*`.

## Decisions and corrections

### Standing rules (word for word)
1. "remediate all findings including the smaller items. /swarm"
2. "commit push and open prs but don't push anything upstream"

### Corrections
| Agent did | User wanted |
| --- | --- |
| Built first local `Itsytv.app` with ad-hoc signing (`CODE_SIGN_IDENTITY="-"`), which complicates macOS Local Network privacy / Little Snitch persistence. | Approved rebuilding with real local Apple Development certificate (`4534F5YJ27`, Team ID `7R26X7HWCC`) ("sure"). |
| Initial `itsytv-macos` audit noted `../itsytv-core` was unverified. | User pointed to `~/itsytv-core/` and requested `"both"` (audit `itsytv-core` and verify `itsytv-macos` against it). |

### Decisions
| Decision the user made or accepted | Why |
| --- | --- |
| Audit both `itsytv-macos` and `itsytv-core` ("both") | Full cross-repo coverage including `ItsytvCore` protocol and tests. |
| Remediate all findings including smaller items via `/swarm` | Clean up security, concurrency, UI, and lean debt in one pass. |
| Sign local `Itsytv.app` builds with Apple Development cert `4534F5YJ27` (`TeamIdentifier=7R26X7HWCC`) | Stable identity for macOS Local Network privacy, Keychain, and Little Snitch rules (overrides upstream Team ID `R892A93W42` in `project.yml`). |
| Commit, push, and open PRs on `origin` (`yepjules/*`) only, never `upstream` | Keep changes in personal forks without notifying or modifying `nickustinov/*`. |
| Apply both Codex P2 fixes (`3923ab6`, `42739ec`), re-verify, push, and reply inline ("yes") | Close valid edge cases caught by automated PR review. |
| Rebuild Release `Itsytv.app` and install to `/Applications/Itsytv.app` ("rebuild and put in my apps folder") | Run the post-review build locally. |
| Switch both repos to fast-forwarded `main`, delete merged local `fix/ponytail-audit-remediation` branches, commit handoff to `itsytv-macos` `main`, and leave `itsytv-core/Package.resolved` uncommitted | Clean git closeout without reviving deleted merged feature branches or adding lockfile churn. |

### Changed or rejected
- Ad-hoc code signing (`-`) → Manual signing with local Apple Development certificate `4534F5YJ27` / Team ID `7R26X7HWCC` (for persistent macOS Local Network and Keychain identity).
- Rejected: Pushing anything to `upstream` (`nickustinov/*`) (explicit user constraint).
- Rejected: Committing or discarding `/Users/jules/itsytv-core/Package.resolved` during closeout (left uncommitted per user choice and closeout non-discard policy).

## Artifacts and provenance
- **Canonical code repositories (post-merge):**
  - `/Users/jules/itsytv-macos` (`main` @ `c681147`, `origin` = `https://github.com/yepjules/itsytv-macos.git`, `upstream` = `https://github.com/nickustinov/itsytv-macos.git`)
  - `/Users/jules/itsytv-core` (`main` @ `0fba4b1`, `origin` = `https://github.com/yepjules/itsytv-core.git`, `upstream` = `https://github.com/nickustinov/itsytv-core.git`)
- **Installed application bundle:** `/Applications/Itsytv.app` (Release arm64 build from `42739ec` + `3923ab6`, signed with `TeamIdentifier=7R26X7HWCC`). Previous copy was moved to `~/.Trash`.
- **Pull requests (merged):**
  - `https://github.com/yepjules/itsytv-core/pull/1`
  - `https://github.com/yepjules/itsytv-macos/pull/1`
- **Session transcript & evidence ledger:**
  - `/Users/jules/.gemini/antigravity/brain/cd9951ab-f114-44e9-8243-d9a0bbce3053/.system_generated/logs/transcript.jsonl`
  - Antigravity session ledger (`session_ledger.py show --platform antigravity --session-id cd9951ab-f114-44e9-8243-d9a0bbce3053`)
- **This handoff (canonical):** `/Users/jules/itsytv-macos/docs/handoffs/2026-12-24-152545-ponytail-audit-remediation.md`
- **Source gaps:** None for completed work; `build/` and `itsytv.xcodeproj` in `/Users/jules/itsytv-macos` are generated/gitignored artifacts.

## Verification evidence
- **Unit tests (`itsytv-core`):** `cd /Users/jules/itsytv-core && swift test` — **passed** (`255/255` tests, 0 warnings, 0 errors; recorded in ledger at `2026-12-23T20:13:26Z` on `3923ab6`).
- **Builds & unit tests (`itsytv-macos`):** `xcodegen generate --quiet`, `xcodebuild build -scheme itsytv`, `xcodebuild build -scheme itsytv-appstore ... CODE_SIGNING_ALLOWED=NO`, and `xcodebuild test -scheme itsytv -only-testing:itsytvTests` — **all passed** (`77/77` tests, 0 warnings, 0 errors; recorded in ledger at `2026-12-23T20:14:00Z` on `42739ec`).
- **Shell syntax check:** `bash -n /Users/jules/itsytv-macos/scripts/build-release.sh` — **passed** (`2026-12-23T19:06:12Z`).
- **Code signature verification:** `codesign --verify --deep --strict /Applications/Itsytv.app` — **passed** on `2026-12-23`; `codesign -dv /Applications/Itsytv.app` live-rechecked `2026-12-24` (`Identifier=com.itsytv.app`, `TeamIdentifier=7R26X7HWCC`).
- **Runtime / live connectivity check:** Verified via `/usr/bin/log` on `2026-12-23` after Little Snitch filter stop + Mac restart (`Studio Apple TV` Companion Link + AirPlay 2 MRP tunnel healthy with 30s heartbeats, zero errors).
- **External effects:**
  - Pushed branches and opened PR #1 on `yepjules/itsytv-core` and `yepjules/itsytv-macos` (both later merged by user; remote branches deleted on GitHub).
  - Posted inline replies on Codex review threads (`#discussion_r5038076991` and `#discussion_r5038081617`).
  - Renamed this Antigravity conversation via `ConversationService/UpdateConversation` and verified verbatim via `GetConversation` (`2026-12-24`).
- **Ledger note:** `session_ledger.py` reports `Successful verification after last captured mutation: no` because post-test mutations (installing `/Applications/Itsytv.app`, closeout git fast-forwards, and writing this handoff) occurred after the last captured `xcodebuild test` run; no source files changed after the passing test runs.

## Failures, risks, and retry safety
- **Local Xcode signing override required:** `project.yml` carries upstream `DEVELOPMENT_TEAM: R892A93W42`. Local builds must override `CODE_SIGN_STYLE=Manual`, `CODE_SIGN_IDENTITY="<local Apple Development cert 4534F5YJ27>"`, `DEVELOPMENT_TEAM="7R26X7HWCC"`, `PROVISIONING_PROFILE_SPECIFIER=""` (never edit `project.yml` unless intentionally changing the repo config).
- **DerivedData collision pitfall:** Running `xcodebuild build -scheme itsytv-appstore ... CODE_SIGNING_ALLOWED=NO` with the same `-derivedDataPath build` overwrites the signed direct `Itsytv.app`. Always use a separate derived data path or rebuild the signed direct `itsytv` scheme afterward.
- **zsh `log` builtin shadow:** In zsh, bare `log show` fails (`too many arguments`); always invoke `/usr/bin/log`.
- **Network filter / macOS Local Network privacy:** Little Snitch 7.0 + macOS Local Network privacy can silently stall LAN TCP SYNs to Apple TV after app re-signing or OS updates.
- **`itsytv-core/Package.resolved`:** Left dirty with a 1-line `originHash` diff from `swift test`. Do not silently discard or stage it with `git add .`; decide explicitly before committing in `itsytv-core`.
- **Upstream separation risk:** Both forks have `upstream` remotes pointing to `nickustinov/*`. Always pass `origin` explicitly to `git push` and `--repo yepjules/<repo>` to `gh` commands.

## Open questions
- None. All work and closeout decisions are settled.

## Exact resume procedure
No immediate follow-up is required. If resuming later for new changes, upstreaming, or local rebuilds:

1. **First check (`read-only`):** Inspect repo state and app process:
   ```bash
   git -C /Users/jules/itsytv-macos status --short --branch && git -C /Users/jules/itsytv-core status --short --branch && pgrep -fl Itsytv || true
   ```
2. **If launching the installed app (`locally mutating`):**
   ```bash
   open -a /Applications/Itsytv.app
   ```
3. **If rebuilding locally after new edits (`locally mutating`, requires user request):** Run `xcodegen generate --quiet` and build `itsytv` with `CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=7R26X7HWCC PROVISIONING_PROFILE_SPECIFIER=""` and the `4534F5YJ27` Apple Development identity, then verify `codesign --verify --deep --strict`.
4. **If upstreaming selected bugfixes to `nickustinov/*` (`externally mutating`, approval gate — requires explicit user instruction):** Cherry-pick only bugfix commits (excluding file splits/cleanups and `docs/handoffs/`) onto a clean branch based on `upstream/main`.

## Completion gate
- **Status:** Complete. All audit remediations, Codex review fixes, fork PR merges, Release app installation, local branch cleanup, and conversation rename are finished and verified.

## Conversation organization

```text
Conversation organization

Current chat
- Proposed chat name: 2026-12-23 — itsytv — Audit, swarm fixes, PRs merged, app built
- Recommended conversation project: Decision required: ConversationService exposes only opaque projectId UUIDs (current: 165fcba3-4af6-476b-9711-92c01f4ae8ee, 1 chat) without display names; keep in current project if it is already itsytv-macos, otherwise move to your itsytv project in the sidebar
- Chat-name status: Tool-completed and verified
- Project-placement status: Recommended only
- Evidence: Previous title observed via GetConversation was "Ponytail Audit Command" (pinned: true, projectId: 165fcba3-4af6-476b-9711-92c01f4ae8ee); UpdateConversation set annotations.title to "2026-12-23 — itsytv — Audit, swarm fixes, PRs merged, app built" (63/70) and GetConversation read-back matched verbatim
- User action required: None for rename; if project placement needs adjustment, verify in Antigravity sidebar (exact UI path unverified; required outcome: confirm current chat is in the intended itsytv project)

Successor chat
- Needed: No
```
