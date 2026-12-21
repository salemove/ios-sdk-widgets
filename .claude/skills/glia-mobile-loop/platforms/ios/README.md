# iOS platform

Everything the harness knows about iOS lives in this folder. The shared parts (flow, scenarios,
operator, runner, bookkeeping) call it through the contract in `../README.md` and contain no iOS code.

## Repos and paths

| Name | Path |
|------|------|
| `WT` | `~/.glia-mobile-loop/worktrees/T/<SDK repo>` (SDK worktree; the folder is named after the detected repo, `ios-sdk-widgets`) |
| `CWT` | `~/.glia-mobile-loop/worktrees/T/<CORE_REPO>` (Core worktree, `ios-sdk`; only with local core) |
| App | `~/.glia-mobile-loop/dd/T/Build/Products/Debug-iphonesimulator/GliaTestApp.app` |
| UI test runner build | `~/.glia-mobile-loop/dd/uitests` |

Repo names, base branches and never-committed paths: `repos.conf` (printed by `scripts/repos`). Code rules: the repo's `.claude/CLAUDE.md`.

## Device

Simulator `Harness iPhone 17` (iPhone 17, latest installed iOS), created on first use. Used for the
build, unit tests and scenarios. Snapshot tests run on a second one, `Harness Snapshots`: they only
run on the device the reference images were recorded on (`SNAPSHOT_SIM_TYPE`, `SNAPSHOT_SIM_IOS` in
`repos.conf`; keep them equal to `testedDevices` in `SnapshotTests/SnapshotTestCase.swift`). Other
simulators are never touched. The simulator has no
camera: video scenarios see the fake camera's picture (below), not a real one.

## What is here

| File | Role |
|------|------|
| `build`, `unit-test`, `lint`, `snapshots` | gates (xcodebuild, SwiftLint); reached through `scripts/<name>` |
| `device-prepare` | boot the simulator, install and launch GliaTestApp configured for the harness site, with the fake camera and the console capture |
| `core-local`, `worktree-create`, `worktree-remove` | worktrees of `ios-sdk-widgets` and `ios-sdk`, local Core wiring |
| `driver` | what `scripts/scenario-run` needs from the device: deeplinks (`simctl openurl`), screenshots, video, building and running the XCUITest runner |
| `repos.conf`, `gates.md` | what cannot be detected about the repos; the gate notes that are true only for iOS |
| `lib.sh` | iOS shell helpers (simulator, xcodebuild); loads `scripts/lib.sh` |
| `uitests/` | the XCUITest runner that executes visitor steps (`uitests/README.md`) |
| `fake-camera/`, `net-log/` | libraries injected into the app at launch (the network log is refused until reworked) |
| `APP-HOOKS.md` | the hooks in GliaTestApp and the identifiers in GliaWidgets that scenarios rely on |

Core mode: widgets `development` builds only against unreleased core, hence local core by default;
`core=released` uses the base branch's own pins. Core unit tests have no harness script yet
(`gates.md` in this folder).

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
- Unit tests install GliaTestApp (the test host) on the harness simulator, so run `device-prepare` after them.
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
  lint under 1 s, device-prepare 25 s (cold boot).

## Fake camera (simulator)

The simulator has no camera, and Core SDK compiles its camera capturer out on simulator builds, so a
video call shows no visitor picture. `device-prepare` (also through `scenario-run --prepare`) builds `platforms/ios/fake-camera/HarnessFakeCamera.m` into
`~/.glia-mobile-loop/fake-camera/libHarnessFakeCamera.dylib` and injects it into GliaTestApp at launch with
`DYLD_INSERT_LIBRARIES`. It hooks WebRTC's `RTCPeerConnectionFactory.videoSource` and feeds generated
frames (blue background, moving yellow bar, frame counter) into the visitor's camera source. Screen
sharing and live observation sources are left alone. Nothing in the app, Widgets or Core is changed, so it
works with released Core binaries. On at every launch; it does nothing until a video call starts.
`--no-fake-camera` or `GLIA_HARNESS_FAKE_CAMERA=0` launches without it. The scenario steps
`visitor preview visible` and `visitor preview stays visible` recognise its picture. Check it loaded:
`xcrun simctl spawn <udid> log show --last 1m --predicate 'subsystem == "com.glia.harness"'`.
Verified live on Core 4.1.0 on 2026-12-10: the visitor preview shows the picture and the operator receives it.

## App console log

`device-prepare` launches GliaTestApp with `GLIA_HARNESS_CORE_LOG_FILE` set (an app hook, `APP-HOOKS.md` in this folder), so the app
turns Core's local log level to debug and sends its standard output to `~/.glia-mobile-loop/app-console.raw`:
Core and Widgets log lines, the app's own prints, OpenTelemetry spans and websocket frames. That file is raw
(mode 600) and can hold tokens. At the end of every attempt `scenario-run` copies it to `logs/app.log` with tokens,
JWTs, credentials and long hex strings masked, adds a `=== HH:MM:SS harness: ... ===` line where each deeplink,
operator command and visitor step batch started, and empties the raw file. `app.log` holds chat text, so it stays
in `runs/` and is not given to the verifier. An app that keeps running after a run keeps writing to the raw file
until the next run or `device-prepare`. `GLIA_HARNESS_APP_LOG=0` launches without the capture; an app not launched
by `device-prepare` produces no `app.log`. Do not read the raw file; read `logs/app.log`, or while an attempt is still running (or between runs)
`scripts/scenario-run --app-log [lines]`, which prints the current console output redacted and changes nothing.
Verified on 2026-12-17 with `selftest-offline` (push token masked, raw file emptied).
