# Task-loop harness — implementation plan

Handoff document for a coding agent running on the developer's Mac (Claude Code).
It is self-contained: read it fully before writing anything.

Status when written (2026-12-08): nothing of the harness is built. This file is the only artifact.

---

## 1. Goal

One command takes a Jira ticket (task or bug) for the Glia iOS SDKs to a draft PR, verified
on the iOS simulator against a real operator in GliaHub:

```
ticket -> acceptance criteria (human approves) -> [bug: reproduce] -> code + unit tests
       -> build / unit tests / lint -> simulator scenario with operator in Chrome
       -> pass: draft PR with evidence | fail: report + proposed fix -> loop (max 5)
```

## 2. Decisions (all agreed with the owner — do not reopen without asking)

| # | Topic | Decision |
|---|-------|----------|
| 1 | Repos in scope | `ios-sdk-widgets` and `ios-sdk` (core). Core-only tasks are still verified through GliaTestApp. |
| 2 | Cross-repo tasks | Two PRs, one per repo, linked to each other, core first. |
| 3 | Engagement types | Chat first; then audio and video up to "connected"; then secure messaging. Call Visualizer and push are later. |
| 4 | Authenticated visitor | Owner supplies a script that generates the JWT. Harness calls it and passes the token to the app. |
| 5 | Criteria approval | Mandatory human stop before coding. Criteria must be short and instantly readable (format in section 7). |
| 6 | On success | Commit to a `MOB-xxxx-...` branch, push, open a DRAFT PR. Never merge. Never change Jira status. |
| 7 | Loop limit | 5 attempts, then stop with a report. |
| 8 | Vague tickets | Harness drafts criteria; owner corrects them at the approval stop. |
| 9 | Bugs | Reproduce first (max 2 attempts on simulator). If not reproducible, or the harness cannot drive the conditions: stop and report; the owner decides. No automatic unit-test-only fix (`flows/bug.md`). |
| 10 | Blocking gates | Build, unit tests, lint, simulator scenario. Snapshot tests run and are reported, not blocking. |
| 11 | Who judges | Script assertions (XCUITest + operator scripts) decide pass/fail. A separate verifier agent reviews screenshots against criteria and may only ADD a failure. |
| 12 | Evidence | Checkpoint screenshots + result table in the PR. Video only on failure. |
| 13 | Flaky runs | One automatic retry; reported as "flaky", never as a clean pass. |
| 14 | Environment | Beta. Site and queue are dedicated to the harness. |
| 15 | Config | Environment variables loaded from an untracked file outside the repo (section 5). Never print values. |
| 16 | Working copy | Harness works in separate git worktrees. It never touches the owner's checkouts. |
| 17 | Concurrency | One task at a time (one operator, one simulator). |
| 18 | Operator UI | GliaHub on beta, in a dedicated Chrome profile the owner logs into. Harness assumes logged in; if not, it stops and asks the owner. |
| 19 | App changes | Test-only hooks in GliaTestApp and accessibility identifiers in GliaWidgets are accepted. They ship as ordinary PRs. |
| 20 | Tooling | Node + Playwright may be installed on the Mac. |
| 21 | Audience | Built for one developer first. Scenario files stay platform-neutral (Android may reuse them). |
| - | Visitor automation | XCUITest, in the harness's own Xcode project, driving GliaTestApp by bundle id. No target added to `GliaWidgets.xcodeproj`. |
| - | Operator automation | Playwright scripts attached over CDP. Not the Claude in Chrome extension, not an MCP server. |
| - | Media | Simulator limits accepted: verify "call connected + correct UI state" only. |
| - | Isolation | Everything in one skill folder (section 4). Do not edit `.claude/settings*.json`, `.claude/CLAUDE.md`, `.mcp.json`, or other skills. Must be exportable by copying the folder. |

## 3. Facts about the repos

Verified by reading the widgets checkout on 2026-12-08:

- Local core switch: `scripts/local-core enable [path] | disable | status`. `enable` writes an untracked
  `WidgetsDependencies/Package@swift-5.10.swift`; path defaults to `../ios-sdk`. Packages must be re-resolved after switching.
- Test app: scheme `GliaTestApp`, bundle id `com.glia.GliaTestApp`, URL scheme `glia://`.
- Launch environment read by GliaTestApp: `CONFIGURATION_URL` (a `glia://configure?...` URL applied at launch),
  `SET_ANIMATION_ENABLED=false`, `ENABLE_PUSH_NOTIFICATIONS=true`.
- Deeplinks today (`GliaTestApp/Services/`): host `configure` (query: `site_id`, `env` = beta|us|eu|<url>, optional
  `queue_id`, `visitor_context_asset_id`, `manual_locale_override`) and `widgets/settings`. Nothing else.
- `GliaTestApp/Services/AppState.swift` already has `configure`, `startChat`, `startAudioCall`, `startVideoCall`,
  `startSecureMessaging`, `endEngagement`, `clearSession`.
- Identifiers exist for the main screen (`main_chat_button`, `main_audio_button`, `main_video_button`,
  `main_secure_messaging_button`, `main_toggle_authenticate_button`, `screen_main`), settings (`settings_*`) and chat
  (`chat_root_view`, `chat_textView`, `chat_sendButton`, `chat_typingIndicator`, `header_close_button`, `call_root_view`,
  `survey_submit_button`). Gaps: message bubbles and some alerts use displayed text as the identifier.
- CI simulator: iPhone 16, iOS 18.6 (`bitrise.yml`). Use the same.
- Lint: `scripts/swiftlint.sh`. Git hooks in `.git-hooks` (pre-commit, prepare-commit-msg). PR template in `.github/`.
- Repo rule (`.claude/CLAUDE.md`): Jira through `acli`, never MCP; GitHub through `gh`.
- Other schemes: `GliaWidgets`, `GliaWidgetsTests`, `SnapshotTests`, `TestingApp`, `TestingAppTests`.

NOT verified — check before relying on them:

- Exact `xcodebuild` invocations for build and unit tests (derive from `bitrise.yml` / `fastlane/Fastfile`).
- `Pods/` is not tracked in git, so a fresh worktree has none: find out what it is needed for and how to restore it. Same question for `SnapshotTests/__Snapshots__` (`make clone-snapshots`).
- How `ios-sdk` builds as a local package from a worktree path (pass the path explicitly to `local-core enable`).
- GliaHub page structure and selectors (can only be built against the live page).
- That XCUITest segments can attach to an already running app across separate `xcodebuild` invocations
  without relaunching it (use `XCUIApplication(bundleIdentifier:).activate()`, never `launch()`). Prove this in phase 3.
- Whether `simctl openurl` with `glia://` shows a system confirmation on this iOS version.

## 4. Layout

```
ios-sdk-widgets/.claude/skills/task-loop/
  PLAN.md            this file
  SKILL.md           the loop (phase 6); declares the tools it needs in its own frontmatter
  env.example        variable NAMES only
  scripts/           gates and setup; each prints a short summary and returns an exit code
  uitests/           standalone Xcode project with XCUITest segments
  operator/          Playwright commands + selectors in ONE file
  scenarios/         platform-neutral scenario files
  templates/         criteria, report, PR body
  .gitignore         ignores runs/, node_modules/, build output
  runs/MOB-xxxx/     criteria, logs, screenshots, report per task
```

Scripts take the worktree path as an argument; they never assume the current directory is the working copy.

The only changes outside this folder are the phase 1 app hooks (GliaTestApp, GliaWidgets), delivered as a normal PR.

## 5. Configuration

File outside the repo, e.g. `~/.glia-harness/env`, loaded by `scripts/env-check`:

```
GLIA_HARNESS_ENV=beta
GLIA_HARNESS_SITE_ID=
GLIA_HARNESS_QUEUE_ID=
GLIA_HARNESS_JWT_SCRIPT=        # path to owner's script; prints a JWT to stdout
GLIA_HARNESS_CORE_PATH=         # owner's ios-sdk checkout (source for the core worktree)
GLIA_HARNESS_CDP_URL=http://127.0.0.1:9222
```

`env-check` fails with the NAME of any missing variable. No script may echo values or write them to `runs/`.

Operator Chrome (owner starts it and logs into GliaHub once; login persists in the profile):

```
/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome \
  --remote-debugging-port=9222 --user-data-dir="$HOME/.glia-harness/chrome-profile"
```

A non-default `--user-data-dir` is required: Chrome 136+ ignores the debugging port on the default profile.

## 6. Phases

Do them in order. Do not start a phase until the previous "done when" holds. Phases 1-5 carry the risk; phase 6 is assembly.

### Phase 1 — App hooks (PR to ios-sdk-widgets)
- New deeplink handler(s) in `GliaTestApp/Services/`: start chat / audio / video / secure messaging, end engagement,
  clear session, authenticate with a token, de-authenticate. Thin wrappers over `AppState`.
- Unit tests for the handlers, following `TestingAppTests/DeeplinkService/`.
- Stable identifiers where missing (message bubbles by role + index, alerts, call buttons).
- A readable engagement-state marker in GliaTestApp (an element with a fixed identifier whose value is the state), and/or stable log lines.
- Done when: with the app launched via `CONFIGURATION_URL`, a chat can be started and ended using only `xcrun simctl openurl`.

### Phase 2 — Gates and setup scripts
- `env-check`, `worktree-create <ticket>`, `worktree-remove <ticket>`, `core-local <worktree> <core-path>`,
  `build`, `unit-test`, `lint`, `snapshots` (report only), `sim-prepare` (boot iPhone 16 / iOS 18.6, uninstall + install,
  `simctl privacy grant` microphone and camera, launch with `SIMCTL_CHILD_CONFIGURATION_URL` and `SIMCTL_CHILD_SET_ANIMATION_ENABLED=false`).
- Output: at most ~20 lines on success; on failure the first real error, with the full log saved under `runs/`.
- Done when: each script returns 0 on a clean checkout and non-zero on an injected failure (compile error, failing test, lint violation).

### Phase 3 — Visitor side
- `uitests/`: minimal Xcode project with one UI test bundle targeting `com.glia.GliaTestApp` by bundle id.
- Segments = individual test methods run with `xcodebuild test-without-building -only-testing:...`.
  Parameters via `TEST_RUNNER_*` environment variables. Screenshot at every checkpoint, saved to `runs/`.
- Rules: find by identifier only; wait on state with timeouts, never `sleep`; never `launch()` mid-scenario.
- Done when: segment "start chat -> queued" passes 5 times in a row, and attaching to the running app across two invocations is proven.

### Phase 4 — Operator side
- `operator/`: Node + Playwright, `chromium.connectOverCDP(GLIA_HARNESS_CDP_URL)`. Commands: `check`, `accept`,
  `send "<text>"`, `expect-message "<text>"`, `end`. All selectors in one file. Never close the owner's window.
- `check` distinguishes: Chrome unreachable / not logged in / logged in but unavailable / ready.
- On a selector failure: save DOM snapshot + screenshot to `runs/` so the selector can be repaired.
- Done when: `check` reports each of the four states correctly, and `accept` takes a chat queued by phase 3.

### Phase 5 — First end-to-end scenario
- `scenarios/chat-basic`: visitor starts chat -> operator accepts -> visitor sends -> operator sees -> operator replies -> visitor sees -> operator ends -> visitor sees ended state.
- Scenario format: platform-neutral steps (`visitor: <segment>`, `operator: <command>`, `expect: <state>`); a runner alternates the two sides.
- Done when: 5 green runs in a row AND a deliberately broken build (e.g. send button disabled) fails the scenario.

### Phase 6 — The loop (SKILL.md)
Input: ticket key. Steps:
1. `env-check`, `operator check`. If the operator is not ready: stop and ask the owner.
2. Read the ticket with `acli`. Decide scope: widgets, core, or both.
3. Write criteria (section 7) to `runs/<ticket>/criteria.md`. STOP for approval.
4. Create worktree(s). Enable local core if core is in scope.
5. Bugs only: reproduce (section 8).
6. Implement + unit tests.
7. Gates: build, unit-test, lint (blocking); snapshots (report).
8. Run the scenario(s) mapped from the `[sim]` criteria. One retry on failure; mark flaky.
9. Verifier: a fresh subagent gets only criteria + screenshots + result table, and may add failures.
10. Pass -> commit, push, draft PR from the template with evidence. Fail -> write report with proposed fix, go to 6.
11. After 5 attempts: stop, final report, leave worktree in place.
- Done when: one real ticket goes from key to draft PR with evidence, with one human stop.

### Phase 7 — More scenarios
Audio and video to connected, secure messaging, authenticated visitor (JWT script), operator-ended engagement, survey, transfer/queue.

### Phase 8 — Hardening
Replay 3-5 past tickets, including one cross-repo and one hard-to-reproduce bug. Record time per loop, false passes, false failures. Fix the causes.

## 7. Acceptance criteria format

At most 6 lines. One behaviour per line. Plain language, "When ... then ...". Each tagged `[sim]`, `[unit]` or `[manual]`.
End with one "Not covered" line.

```
MOB-1234 — Operator reconnect keeps visitor video
1. [sim]  When the operator reconnects during a video call, then the visitor's own video is still shown.
2. [sim]  When the operator reconnects, then the call timer keeps running.
3. [unit] When reconnect fails, then the call ends with the standard error alert.
Not covered: real camera output (simulator).
```

## 8. Bug policy

1. Write the reproduction as a scenario; run it on the unfixed code. Max 2 attempts.
2. Reproduced -> the same scenario must fail before the fix and pass after it.
3. Not reproduced, or the conditions cannot be driven -> stop and report; the owner decides what happens next.
   Only on the owner's decision to fix anyway: a unit test that fails for the suspected cause before the fix, and the PR
   states: "Not reproduced on simulator; fixed from the suspected cause on the owner's decision; verified by unit test."
   Details: `flows/bug.md`.

## 9. Hard rules

- Never merge, never change Jira status, never force-push, never push to a default branch.
- Never touch the owner's working copies; worktrees only.
- Never print or store secret values; never commit the env file.
- Never edit Claude settings, `.mcp.json`, or files outside the skill folder (phase 1 PR excepted).
- Pass/fail comes from exit codes and assertions. A model's opinion can fail a run, never pass it.
- Stop and ask the owner when: operator not ready, criteria not approved, a decision in section 2 would need to change.

## 10. Needed from the owner before phase 4-6

- `~/.glia-harness/env` filled in (site, queue, JWT script path, core path).
- Dedicated Chrome profile started with the command in section 5 and logged into GliaHub on beta.
