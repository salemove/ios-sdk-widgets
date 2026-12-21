# glia-mobile-loop scripts

Gates and setup for the harness (PLAN.md phase 2). Each script takes the worktree path as an
argument and never relies on the current directory. bash, no extension, `-h` prints usage.

Two kinds of script live here:

- **Shared** (platform-neutral): `env-check`, `chrome-start`, `jwt`, `scenario-run`, `scenario-status`,
  `failure-log`, `run-cost`, `platform`, `platform-exec`, `lib.sh`.
- **Platform commands**: `build`, `unit-test`, `lint`, `snapshots`, `device-prepare`, `core-local`,
  `worktree-create`, `worktree-remove`. Each is a three-line wrapper that detects the platform of the
  worktree it is given (`scripts/platform`: an Xcode project or `Package.swift` in the repo root means
  `ios`, Gradle files mean `android`; with no worktree argument, the repo this skill is installed in)
  and runs `platforms/<platform>/<command>` with the same arguments and exit code.
  What a platform must provide: `platforms/README.md`. iOS specifics: `platforms/ios/README.md`.

## Conventions

- **Ticket / run dir**: gate scripts accept `--run <TICKET>`. When omitted, the ticket is
  inferred from a worktree under `~/.glia-mobile-loop/worktrees/<TICKET>/…`, else `_adhoc`.
  Output goes to `runs/<TICKET>/` (git-ignored): `logs/<script>-<time>.log`, `xcresult/`,
  `snapshot-artifacts/`, `simulator-udid`, `harness.env` (non-secret paths: `WORKTREE`,
  `DERIVED_DATA`, `APP_PATH`, `SIM_UDID`, `CORE_MODE`, `CORE_WORKTREE`).
- **Build output**: per ticket, `~/.glia-mobile-loop/dd/<TICKET>` (path-hash folder for other
  worktrees).
- **Device**: one dedicated harness simulator or emulator per platform, created on first use and
  used for the build, unit tests and the scenario (iOS snapshot tests have their own). The owner's own devices are never
  touched. iOS: `platforms/ios/README.md`.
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
| 4 | infrastructure: package resolution, device, test runner, build tool failed without a compiler error |

## Scripts

Usage lines of the platform commands are the iOS ones; another platform keeps the command names and exit codes.

| Script | Usage |
|--------|-------|
| `repos` | `repos [<TICKET> \| <dir>]` — prints the detected SDK repo name, the Core repo, base branches, protected branches, test app folder, never-staged paths, the platform folder and, for a ticket with worktrees, its branch and worktree paths. Shared, not a platform command |
| `env-check` | `env-check [--need jwt] [--need core]` — base: `GLIA_HARNESS_ENV SITE_ID QUEUE_ID CDP_URL`; `jwt` adds an executable `JWT_SCRIPT`, `core` adds a `CORE_PATH` that builds as a package |
| `worktree-create` | `worktree-create <TICKET> [slug] [--base <ref>] [--core] [--core-src <path>] [--core-base <ref>]` — branch `<TICKET>[-slug]` from `SDK_BASE` (fetched first, `--no-track`), in a folder named after the detected SDK repo; `--core` also makes `…/<CORE_REPO>` from `GLIA_HARNESS_CORE_PATH` and runs `core-local`. Idempotent; resumes an existing branch |
| `worktree-remove` | `worktree-remove <TICKET> [--force] [--keep-branch]` — removes worktrees, snapshot checkout, local branch, derived data; keeps `runs/`. Refuses (1) on uncommitted/untracked changes or commits on no remote unless `--force` |
| `core-local` | `core-local <worktree> (<core-path> \| --disable \| --status)` — wraps `scripts/local-core`, removes `<dd>/Build`, re-resolves packages. Refuses a main checkout (the owner's) unless `--force` |
| `build` | `build <worktree> [--run T] [--scheme GliaTestApp] [--clean]` |
| `unit-test` | `unit-test <worktree> [--run T] [--only Target/Class[/testMethod()]]… [--scheme S]…` — default schemes `GliaWidgetsTests` + `TestingAppTests`; scheme follows the `--only` target; zero tests run = failure |
| `lint` | `lint <worktree> [--run T] [--base <ref>]` — changed `.swift` files since merge-base: `--strict` (= pre-commit hook); whole `GliaWidgets/`: errors fail, warnings counted (= build phase) |
| `snapshots` | `snapshots <worktree> [--run T] [--only SnapshotTests/…]… [--setup-only]` — report only |
| `device-prepare` | `device-prepare <worktree> [--run T] [--app <.app>] [--no-launch] [--show] [--no-fake-camera]` — boot, uninstall, install, grant mic+camera, launch with `CONFIGURATION_URL` + `SET_ANIMATION_ENABLED=false`; prints UDID |
| `run-cost` | `run-cost <TICKET> [--since ISO] [--until ISO] [--session ID] [--quiet]` / `--touch` / `--mark <label>` — tokens and API list-price cost of a run from Claude Code's session logs (orchestrator + subagents), split by phase; writes `runs/<T>/cost.md` + `cost.json`. Automatic: every script records the start (`--touch`) and refreshes the report on exit; each `attempt-<n>/` folder is a phase. Prices: `scripts/prices.json`. Exit 0 / 1 nothing to report / 2 usage |
| `failure-log` | `failure-log add --json <file>` / `classify <id> <sdk\|harness\|environment\|unknown> --reason "…"` / `decide <id> <open\|fix-sdk\|fix-harness\|accept-flaky\|ignore> [--note "…"]` / `index` — the failure log in `failures/`: one folder per failed scenario try (what failed, expected and actual, likely cause, build, retry, earlier occurrences, two screenshots, the owner's decision) and an index. `scenario-run` adds entries itself |
| `scenario-status` | `scenario-status` / `scenario-status promote <name> --shown-failing "…" --owner-reviewed` — status and live history of every scenario; promotes a draft to verified only when the rule in `scenarios/README.md` is met |
| `platform` | `platform [<dir>]` — prints the platform of a repo (`ios`, `android`); `GLIA_HARNESS_PLATFORM` overrides. Exit 3 when the repo is not recognised or `platforms/<name>/` is not set up |
| `regression-run` | `regression-run <worktree> --name <build-name> [--ref <label>] [--only a,b] [--no-drafts]` — every scenario against one built worktree: verified first (they make the verdict), drafts after (never counted); each is one `scenario-run --prepare --retry --video-on-failure`. Writes `runs/regression/<date>-<name>/report.md`. Exit 0 PASS, 1 FAIL, 3 NOT RUN, 4 INCOMPLETE, 5 FLAKY |
| `chrome-start` | `chrome-start [--url <url>]` — operator Chrome with `--remote-debugging-port` from `GLIA_HARNESS_CDP_URL` and `--user-data-dir=~/.glia-mobile-loop/chrome-profile`; URL default `GLIA_HARNESS_HUB_URL` or `https://app.beta.glia.com/`; exits 0 without starting if CDP already answers |
| `jwt` | `jwt` — runs `GLIA_HARNESS_JWT_SCRIPT`, writes the token to a mode-600 file in a private temp dir, prints only the path. Caller deletes that dir after use |
| `scenario-run` | `scenario-run <scenario> <worktree> [--run T] [--retry] [--video-on-failure] [--prepare] [--app <.app>] [--offline] [--no-operator-screenshots]`, `scenario-run --dry-run <scenario\|all>` — python3 (stdlib only). Runs a `scenarios/*.scenario`: visitor through the platform driver (`platforms/<platform>/driver`: deeplinks + batched UI test steps), operator via `operator/operator`. `scenario-run --app-log [lines]` prints the app's console output, redacted. Writes `runs/T/scenario/<name>/summary.md` + `attempt-<n>/`. Exit codes differ: 0 pass, 1 scenario failed, 2 usage/invalid scenario, 3 environment not ready (not run), 4 infrastructure, 5 FLAKY (passed only on retry). Details: `scenarios/README.md` |

## Typical sequence

```
scripts/env-check [--need core]
scripts/worktree-create MOB-1234 short-slug --core      # --core: the SDK base branch needs Core's base branch
scripts/repos MOB-1234                                   # prints SDK_WORKTREE; below it is $WT
scripts/build $WT && scripts/unit-test $WT --only GliaWidgetsTests/FooTests && scripts/lint $WT
scripts/unit-test $WT                                     # full, before the scenario
scripts/snapshots $WT                                     # report only
scripts/device-prepare $WT                                  # last: unit tests reinstall the app
```
