# Gates (step 7)

`SK` = this skill's folder, `WT`/`CWT` = the ticket's widgets/core worktrees, `RUN` = `SK/runs/T`,
`n` = current attempt. Record every gate in `RUN/attempt-n/gates.md`:

```
| Gate | Command | Exit | Summary line | Log |
```

## Order (blocking unless marked)

1. `SK/scripts/build WT --run T`
2. `SK/scripts/unit-test WT --run T` (full: GliaWidgetsTests + TestingAppTests).
   Add `--scheme GliaTestAppTests` when that scheme exists
   (`ls WT/GliaWidgets.xcodeproj/xcshareddata/xcschemes`) and GliaTestApp code changed.
3. `[unit]` criteria: `SK/scripts/unit-test WT --run T --only <id> [--only <id>]…` with every test id
   recorded in `state.md`. A filter that matches no test exits 1, so this proves the tests exist and ran.
4. `SK/scripts/lint WT --run T` (changed files `--strict`, judged only on the lines the run changed; base from `META`).
5. Core in scope: core unit tests (below).
6. `SK/scripts/snapshots WT --run T` — REPORT ONLY (below).

Then step 8 (`scenario-run --prepare` reinstalls the app; unit tests and snapshots must run before it).

Exit codes (all scripts): 0 pass · 1 gate failed · 2 usage (fix the call) · 3 precondition ·
4 infrastructure. 3/4 never consume an attempt: fix what the message names and rerun once; if it
persists, STOP and ask. Never interpret a 3/4 as a pass.

## "Unreleased core" signature

Widgets `origin/development` uses core API that the released xcframework (pinned in
`WidgetsDependencies`) lacks. Signature in `build` output / log:

- `value of type 'GliaCore…' has no member '…ForWidgets'` (seen: `fileUploadAvailabilityStreamForWidgets`
  in `CoreSDKClient.Live.swift`), or other "has no member" / "cannot find … in scope" errors in
  `GliaWidgets/Sources/CoreSDKClient/` that name core types.

Then run `SK/scripts/core-local WT --status`:
- released core active → environment, not the task: rerun `SK/scripts/worktree-create T <slug> --core` (idempotent; needs `GLIA_HARNESS_CORE_PATH`), then build again.
- local core active, core NOT in scope → core `origin/development` and widgets disagree: STOP and say so (not the task's failure).
- local core active, core in scope → treat as your own code failure (your core change broke the API).

## Triage of a red blocking gate

The decision is always made by an exit code, never by reasoning that a failure "looks unrelated".

**Build (1):** compile error in the change → attempt failed. Only exception: the core signature above.

**Lint (1):** violation on a line the run added or changed → attempt failed (run `lint` already in step 6 to
avoid wasting an attempt). Violations on older lines or in untouched files never fail the gate; they are counted in the output.
If the commit hook later rejects the commit because of old violations in a touched file, that is not yours to fix: STOP and ask.

**Unit tests (1):** take the failing ids from the output (`Target/Class/testFoo()`; pass to `--only`
without the parentheses).
1. Failing test is in a file the diff touches, or tests a type the diff changes → caused by the change: attempt failed. No further triage.
2. Otherwise rerun it alone once: `SK/scripts/unit-test WT --run T --only <id>`.
   - exit 0 → rerun the full `unit-test` once. Exit 0 → gate passes with label **FLAKY (<id>)**
     in `gates.md` and the PR (decision 13: never a clean pass). Exit 1 again → go to 3.
   - exit 1 → go to 3.
3. Base comparison (widgets-only scope; with core in scope STOP and ask instead):
   ```
   git -C WT worktree add --detach ~/.glia-mobile-loop/worktrees/T/base-widgets $(git -C WT merge-base HEAD <BASE from META>)
   SK/scripts/core-local ~/.glia-mobile-loop/worktrees/T/base-widgets CWT --run T
   SK/scripts/unit-test ~/.glia-mobile-loop/worktrees/T/base-widgets --run T --only <id>     # same mode as the failure: alone or full
   git -C WT worktree remove ~/.glia-mobile-loop/worktrees/T/base-widgets
   SK/scripts/build WT --run T                                                          # derived data is shared: rebuild the ticket
   ```
   The base worktree shares the ticket's derived data (no extra 2.5 GB) because the scripts infer the
   ticket from the path. Check free disk before (step 1.2 thresholds).
   - base fails the same way → **pre-existing**: STOP and ask the owner, with both log paths. Only the
     owner can accept it; record the decision in `state.md` → Owner decisions, and list it in the PR
     under Gates as "pre-existing, accepted by owner".
   - base passes → caused by the change: attempt failed.

Known order-dependent test (APP-HOOKS.md §4):
`SecureConversationsTranscriptModelTests.testStartLoadsConfigurationAndChatHistoryAndGetUnreadMessageCount`.
It still goes through the triage; knowing it does not make it green.

Never: skip, disable, delete or edit a test you did not write for this ticket; rerun more often than
stated above; change schemes, test plans or `.swiftlint.yml`.

## Core unit tests (no harness script yet)

`scripts/unit-test` only drives the widgets workspace. Until a core gate script exists:
- Derive the command from `CWT/GliaCoreSDK/fastlane/Fastfile` (the `scan` lane, scheme `GliaCoreSDK`)
  as a plain `xcodebuild test` on the harness simulator (UDID in `RUN/simulator-udid`, else
  `xcrun simctl list devices | grep "Harness iPhone 17"`), with `-derivedDataPath ~/.glia-mobile-loop/dd/T-core`
  (+~2 GB: check disk) and `-parallel-testing-enabled NO` (MediaManager suites crash on a known,
  pre-existing GliaTelemetry race when run in parallel). Log to `RUN/logs/core-unit-test-<time>.log`.
- If the core workspace needs a `Pods/` folder the worktree lacks, or the command is unclear: STOP and
  ask the owner once; record the confirmed command in `state.md` and reuse it.
- Exit 0 → pass. Exit 65 or compile errors in the log → gate failed. Anything else → infrastructure.
- Quote the exact command in the PR.
- `worktree-remove` does not delete `~/.glia-mobile-loop/dd/T-core`; tell the owner at the end (`rm -rf` it by hand).

## Snapshots (report only, decision 10)

`SK/scripts/snapshots WT --run T` → 0: report produced (counts, failing names, diffs in
`RUN/snapshot-artifacts/`); 3: reference images unavailable → report "not run (references unavailable)";
4: could not run → report "not run (infrastructure)". It never blocks and never consumes an attempt.
- Never record or regenerate references; never commit to the snapshots repo.
- Failures in views the change touched: PR says "Snapshot references need updating in
  ios-widgets-snapshots (owner)" and lists them. Failures elsewhere: list them as observed.
