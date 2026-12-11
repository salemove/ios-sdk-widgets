# glia-mobile-loop scripts

Gates and setup for the harness (PLAN.md phase 2). Each script takes the worktree path as an
argument and never relies on the current directory. bash, no extension, `-h` prints usage.

## Conventions

- **Ticket / run dir**: gate scripts accept `--run <TICKET>`. When omitted, the ticket is
  inferred from a worktree under `~/.glia-mobile-loop/worktrees/<TICKET>/…`, else `_adhoc`.
  Output goes to `runs/<TICKET>/` (git-ignored): `logs/<script>-<time>.log`, `xcresult/`,
  `snapshot-artifacts/`, `simulator-udid`, `harness.env` (non-secret paths: `WORKTREE`,
  `DERIVED_DATA`, `APP_PATH`, `SIM_UDID`, `CORE_MODE`, `CORE_WORKTREE`).
- **Derived data**: per ticket, `~/.glia-mobile-loop/dd/<TICKET>` (path-hash folder for other
  worktrees). App: `<dd>/Build/Products/Debug-iphonesimulator/GliaTestApp.app`.
- **Simulator**: dedicated `Harness iPhone 17` (iPhone 17, latest installed iOS), created on
  first use. Used for the build, unit tests, snapshots and the scenario. Other simulators are never touched.
- **Env**: `~/.glia-mobile-loop/env` (or `GLIA_HARNESS_ENV_FILE`), parsed and never `source`d. A non-empty
  variable already in the process environment wins over the file. Only variable NAMES are printed.
- **Output**: a few lines on success. On failure: the first errors and the path of the full log.

## Exit codes (all scripts)

| Code | Meaning |
|------|---------|
| 0 | passed / done (`snapshots`: report produced, even with failing snapshots) |
| 1 | gate failed: compile error, failing test, no test matched, lint violation, missing variable, removal refused |
| 2 | usage error |
| 3 | precondition missing: worktree, tool, runtime, built app, env file, snapshot images |
| 4 | infrastructure: package resolution, simulator, test runner, xcodebuild failed without a compiler error |

## Scripts

| Script | Usage |
|--------|-------|
| `env-check` | `env-check [--need jwt] [--need core]` — base: `GLIA_HARNESS_ENV SITE_ID QUEUE_ID CDP_URL`; `jwt` adds an executable `JWT_SCRIPT`, `core` adds a `CORE_PATH` that builds as a package |
| `worktree-create` | `worktree-create <TICKET> [slug] [--base <ref>] [--core] [--core-src <path>] [--core-base <ref>]` — branch `<TICKET>[-slug]` from `origin/development` (fetched first, `--no-track`); `--core` also makes `…/ios-sdk` from `GLIA_HARNESS_CORE_PATH` and runs `core-local`. Idempotent; resumes an existing branch |
| `worktree-remove` | `worktree-remove <TICKET> [--force] [--keep-branch]` — removes worktrees, snapshot checkout, local branch, derived data; keeps `runs/`. Refuses (1) on uncommitted/untracked changes or commits on no remote unless `--force` |
| `core-local` | `core-local <worktree> (<core-path> \| --disable \| --status)` — wraps `scripts/local-core`, removes `<dd>/Build`, re-resolves packages. Refuses a main checkout (the owner's) unless `--force` |
| `build` | `build <worktree> [--run T] [--scheme GliaTestApp] [--clean]` |
| `unit-test` | `unit-test <worktree> [--run T] [--only Target/Class[/testMethod()]]… [--scheme S]…` — default schemes `GliaWidgetsTests` + `TestingAppTests`; scheme follows the `--only` target; zero tests run = failure |
| `lint` | `lint <worktree> [--run T] [--base <ref>]` — changed `.swift` files since merge-base: `--strict` (= pre-commit hook); whole `GliaWidgets/`: errors fail, warnings counted (= build phase) |
| `snapshots` | `snapshots <worktree> [--run T] [--only SnapshotTests/…]… [--setup-only]` — report only |
| `sim-prepare` | `sim-prepare <worktree> [--run T] [--app <.app>] [--no-launch] [--show] [--no-fake-camera]` — boot, uninstall, install, grant mic+camera, launch with `CONFIGURATION_URL` + `SET_ANIMATION_ENABLED=false`; prints UDID |
| `run-cost` | `run-cost <TICKET> [--since ISO] [--until ISO] [--session ID] [--quiet]` / `--touch` / `--mark <label>` — tokens and API list-price cost of a run from Claude Code's session logs (orchestrator + subagents), split by phase; writes `runs/<T>/cost.md` + `cost.json`. Automatic: every script records the start (`--touch`) and refreshes the report on exit; each `attempt-<n>/` folder is a phase. Prices: `scripts/prices.json`. Exit 0 / 1 nothing to report / 2 usage |
| `failure-log` | `failure-log add --json <file>` / `classify <id> <sdk\|harness\|environment\|unknown> --reason "…"` / `decide <id> <open\|fix-sdk\|fix-harness\|accept-flaky\|ignore> [--note "…"]` / `index` — the failure log in `failures/`: one folder per failed scenario try (what failed, expected and actual, likely cause, build, retry, earlier occurrences, two screenshots, the owner's decision) and an index. `scenario-run` adds entries itself |
| `scenario-status` | `scenario-status` / `scenario-status promote <name> --shown-failing "…" --owner-reviewed` — status and live history of every scenario; promotes a draft to verified only when the rule in `scenarios/README.md` is met |
| `chrome-start` | `chrome-start [--url <url>]` — operator Chrome with `--remote-debugging-port` from `GLIA_HARNESS_CDP_URL` and `--user-data-dir=~/.glia-mobile-loop/chrome-profile`; URL default `GLIA_HARNESS_HUB_URL` or `https://app.beta.glia.com/`; exits 0 without starting if CDP already answers |
| `jwt` | `jwt` — runs `GLIA_HARNESS_JWT_SCRIPT`, writes the token to a mode-600 file in a private temp dir, prints only the path. Caller deletes that dir after use |
| `scenario-run` | `scenario-run <scenario> <worktree> [--run T] [--retry] [--video-on-failure] [--prepare] [--app <.app>] [--offline] [--no-operator-screenshots]`, `scenario-run --dry-run <scenario\|all>` — python3 (stdlib only). Runs a `scenarios/*.scenario`: visitor via deeplinks + batched XCUITest (`uitests/`, built on demand into `~/.glia-mobile-loop/dd/uitests`), operator via `operator/operator`. Writes `runs/T/scenario/<name>/summary.md` + `attempt-<n>/`. Exit codes differ: 0 pass, 1 scenario failed, 2 usage/invalid scenario, 3 environment not ready (not run), 4 infrastructure, 5 FLAKY (passed only on retry). Details: `scenarios/README.md` |

## Typical sequence

```
scripts/env-check [--need core]
scripts/worktree-create MOB-1234 short-slug --core      # --core: widgets development needs core development
WT=~/.glia-mobile-loop/worktrees/MOB-1234/ios-sdk-widgets
scripts/build $WT && scripts/unit-test $WT --only GliaWidgetsTests/FooTests && scripts/lint $WT
scripts/unit-test $WT                                     # full, before the scenario
scripts/snapshots $WT                                     # report only
scripts/sim-prepare $WT                                   # last: unit tests reinstall the app
```

## Facts found while building these

- Fresh worktree needs nothing but the scripts: no CocoaPods (`Pods/` is a leftover; the workspace
  contains only `GliaWidgets.xcodeproj`), no swiftgen (outputs are tracked), git hooks are shared via
  `core.hooksPath=.git-hooks`, packages resolve on the first `xcodebuild`.
- `origin/development` of widgets uses unreleased core API, so it does NOT build against the released
  xcframework pinned in `WidgetsDependencies` — create worktrees with `--core` (core `origin/development`).
- `ios-sdk` builds as a local package from any worktree path (`GliaCoreSDK/Package.swift` with relative
  `../Dependencies` and `../MediaKit`); `local-core enable <path>` takes the path explicitly.
- Snapshot reference images: one bare clone in `~/.glia-mobile-loop/snapshots-cache` (seeded from the owner's
  clone's LFS objects), checked out per worktree as a detached git worktree. Remote has only `master`.
- Unit tests install GliaTestApp (the test host) on the harness simulator, so run `sim-prepare` after them.
- `--only` takes XCTest identifiers without parentheses (`GliaWidgetsTests/ChatItemTests/testFoo`);
  failures are reported as `Target/Class/testFoo()`.
- Disk, simulator: a booted harness simulator downloads Siri/linguistic MobileAssets in the
  background (`mobileassetd` + `nsurlsessiond`): 1.5 GB within ~3 minutes of the first boot
  after `simctl erase`, ~2.7 GB in total on 2026-12-08. Shut the simulator down when idle; `xcrun
  simctl erase <udid>` reclaims it (the open-URL dialog then returns once; `scenario-run` handles it).
- Disk: derived data is about 2.5 GB per ticket and each xcresult bundle tens of MB. `worktree-remove`
  deletes the derived data; `runs/<TICKET>/xcresult` is kept until deleted by hand.
- Timings measured on 2026-12-08 (12-core Mac, another build running): local-core resolve 9 s, build
  with core from sources 39 s (incremental after a one-file change 6 s), one test class 82 s
  (includes building the test bundle), full unit tests 109 s (750 GliaWidgetsTests + 5 TestingAppTests),
  lint under 1 s, sim-prepare 25 s (cold boot).

## Fake camera (simulator)

The simulator has no camera, and Core SDK compiles its camera capturer out on simulator builds, so a
video call shows no visitor picture. `sim-prepare` (also through `scenario-run --prepare`) builds `fake-camera/HarnessFakeCamera.m` into
`~/.glia-mobile-loop/fake-camera/libHarnessFakeCamera.dylib` and injects it into GliaTestApp at launch with
`DYLD_INSERT_LIBRARIES`. It hooks WebRTC's `RTCPeerConnectionFactory.videoSource` and feeds generated
frames (blue background, moving yellow bar, frame counter) into the visitor's camera source. Screen
sharing and live observation sources are left alone. Nothing in the app, Widgets or Core is changed, so it
works with released Core binaries. On at every launch; it does nothing until a video call starts.
`--no-fake-camera` or `GLIA_HARNESS_FAKE_CAMERA=0` launches without it. The scenario steps
`visitor preview visible` and `visitor preview stays visible` recognise its picture. Check it loaded:
`xcrun simctl spawn <udid> log show --last 1m --predicate 'subsystem == "com.glia.harness"'`.
Verified live on Core 4.1.0 on 2026-12-10: the visitor preview shows the picture and the operator receives it.
