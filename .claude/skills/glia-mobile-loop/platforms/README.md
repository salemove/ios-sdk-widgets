# Platforms

The harness is platform-neutral. One folder per platform holds everything that knows the platform's
tools: `platforms/ios/` today. Adding Android means adding `platforms/android/` with the files below;
nothing outside `platforms/` changes.

## How the platform is chosen

`scripts/platform [<dir>]` looks at the repo root: an Xcode workspace, an Xcode project or
`Package.swift` means `ios`; `settings.gradle(.kts)` or `build.gradle(.kts)` means `android`. Commands
that get a worktree use that worktree; commands without one use the repo this skill is installed in.
`GLIA_HARNESS_PLATFORM` overrides the detection. A detected platform without a folder here stops
with exit 3.

## What a platform provides

### `repos.conf` and `gates.md`

`repos.conf` holds what cannot be detected, as `KEY=VALUE` lines without secrets. The SDK repo is
not in it: `scripts/repos` detects it from the checkout the skill is used in and prints it together
with these keys, and the flow text uses only that output.

| Key | Meaning |
|-----|---------|
| `CORE_REPO` | folder name of the Core worktree |
| `CORE_MARKERS` | files that prove a directory is a Core checkout (`env-check --need core`) |
| `SDK_BASE`, `CORE_BASE` | where new work starts and what a draft PR is opened against |
| `PROTECTED_BRANCHES` | branches the harness never pushes to |
| `TEST_APP_DIR` | folder of the test app in the SDK repo |
| `NEVER_STAGE` | paths that are never committed |
| `SNAPSHOTS_REPO` | repo of the snapshot reference images |
| `SNAPSHOT_SIM_TYPE`, `SNAPSHOT_SIM_IOS` | iOS only: device type and iOS version the reference images were recorded on |

`gates.md` holds the gate notes that are true only for the platform: which unit test targets the
full run covers, the form of a test id, the "unreleased core" build signature, how to run Core unit
tests, commit hooks. The shared order and triage are in `references/gates.md`.

`worktree-create` names the SDK worktree folder after the detected repo and the Core one after
`CORE_REPO`, and writes both paths to the ticket's `meta` file.

### Commands (called as `scripts/<name>`, same arguments)

| Command | Must do | Exit codes |
|---------|---------|------------|
| `build <worktree> [--run T]` | build the test app for the harness device | 0 built, 1 compile error, 3 precondition, 4 infrastructure |
| `unit-test <worktree> [--run T] [--only <id>]…` | run unit tests; zero tests run is a failure | 0, 1 failing test, 3, 4 |
| `lint <worktree> [--run T]` | lint the lines changed on the branch | 0, 1 violation, 3 |
| `snapshots <worktree> [--run T]` | snapshot tests, report only | 0 report produced, 3, 4 |
| `device-prepare <worktree> [--run T] [--app <path>]` | boot the harness device, fresh install, launch the test app configured for the harness site (`GLIA_HARNESS_ENV`, `_SITE_ID`, `_QUEUE_ID`), animations off, console capture on (below) | 0 app running, 1, 3, 4 |
| `worktree-create <TICKET> [slug] [--core]` | worktree(s) under `~/.glia-mobile-loop/worktrees/<TICKET>/`, branch `<TICKET>[-slug]`, a `meta` file | 0, 1 branch in use, 3, 4 |
| `worktree-remove <TICKET> [--force]` | remove them; refuse on unpushed work without `--force` | 0, 1 refused |
| `core-local <worktree> …` | point the worktree at a local Core checkout, or back | 0, 3 |

Every command prints a few lines on success, the first errors and a log path on failure, and never
prints values from the env file. Shared helpers: `scripts/lib.sh` (source it from the platform's own `lib.sh`).

### `driver` (called by `scripts/scenario-run`)

An executable that prints `KEY=VALUE` lines. Exit 0 done, 2 usage, 4 the tool failed.

| Call | Prints / does |
|------|---------------|
| `driver info` | `PLATFORM`, `DEVICE_KIND` (simulator, emulator), `DEVICE_NAME`, `URL_SCHEME` of the test app's deeplinks, `VISITOR_DRIVER` (name of the UI test tool), `APP_NAME` |
| `driver device` | `ID` (empty when missing), `STATE` (`ready` or anything else), `APP_PID` (empty when the app is not running), `OS` |
| `driver open-url <id> <url>` | opens a deeplink in the app; on failure `REASON=` without echoing the URL (it can carry a token) |
| `driver screenshot <id> <png>` | writes the screenshot |
| `driver record-video <id> <file>` | records until SIGINT |
| `driver build-visitor-runner --log-dir <dir>` | builds the UI test runner when its sources changed; `RUNNER=<handle>`, `LOG=` when it built |
| `driver run-visitor-steps <id> --runner <handle> --steps <json> --results <json> --log <file> --artifacts <dir> --default-timeout <s> --timeout <s>` | runs the steps in the UI test runner; exit is the tool's own; `REASON=` when it failed before reporting |
| `driver build-info <worktree>` | `CORE=<version or "local checkout">` |

### Visitor steps

`--steps` is a JSON list of segments, the same on every platform:
`{"op": "expectState", "values": ["queued"], "timeout": 30, "index": 3, "label": "expect: state queued", "screenshot": "<png path, optional>"}`.
The operations and their parameters are the ones `scripts/scenario-run` produces from
`scenarios/README.md`; the iOS implementation is `ios/uitests/HarnessUITests/StepRunner.swift`.
`--results` is a JSON list with one object per step that ran:
`{"index": 3, "status": "pass" | "fail" | "infra", "seconds": 1.2, "message": "", "note": "", "screenshot": "<path>"}`.
`fail` is a verdict on the app, `infra` is not.

### The test app

Scenarios only work when the platform's test app has the hooks, with the same names and values on
every platform. Reference: `ios/APP-HOOKS.md`.

- **Deeplinks**: `<scheme>://engagement/start?kind=chat|audio|video|secure_messaging`, `engagement/end`,
  `auth/authenticate?token=…`, `session/clear`; bad input sets the last-error marker and never crashes.
- **State markers**, readable by the UI test tool: `harness_engagement_state`, `harness_auth_state`,
  `harness_last_error`, with the values listed in `ios/APP-HOOKS.md`.
- **Identifiers** in the SDK's views, for example `chat_message_<role>_<n>`.
- **Console capture**: `device-prepare` makes the app write its console output (SDK debug log
  included) to `~/.glia-mobile-loop/app-console.raw`, mode 600. `scenario-run` redacts it into each
  attempt's `logs/app.log` and empties it. A platform that cannot do this still works; there is just no `app.log`.

## Not shared yet

The flow text (`SKILL.md`, `flows/`, `references/`) names no repo: it uses the output of
`scripts/repos` and points to `PLATFORM_DIR/gates.md`. Android needs its own `repos.conf` and
`gates.md`, and the hooks in its test app. Still platform-shaped in the shared text: the `core=`
argument and the local-Core steps assume the SDK has a separate Core repo, and `meta` keeps the key
name `WIDGETS_WORKTREE` (printed as `SDK_WORKTREE`).
