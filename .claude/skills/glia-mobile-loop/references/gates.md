# Gates (step 7)

`SK` = this skill's folder, `WT`/`CWT` = the ticket's SDK/Core worktrees, `RUN` = `SK/runs/T`,
`n` = current attempt. Repo names, bases and `PLATFORM_DIR` come from `SK/scripts/repos T`; what is
true only for one platform (test targets, the core signature, core unit tests) is in
`PLATFORM_DIR/gates.md`: read it with this file. Record every gate in `RUN/attempt-n/gates.md`:

```
| Gate | Command | Exit | Summary line | Log |
```

## Order (blocking unless marked)

1. `SK/scripts/build WT --run T`
2. `SK/scripts/unit-test WT --run T` (full; which targets that is, and when to add one: `PLATFORM_DIR/gates.md`).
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

The SDK base branch can use core API that the released Core (the one pinned on that branch) lacks.
How that looks in the `build` output: `PLATFORM_DIR/gates.md`. When a build error matches it,
run `SK/scripts/core-local WT --status`:
- released core active → environment, not the task: rerun `SK/scripts/worktree-create T <slug> --core` (idempotent; needs `GLIA_HARNESS_CORE_PATH`), then build again.
- local core active, core NOT in scope → Core's base branch and the SDK disagree: STOP and say so (not the task's failure).
- local core active, core in scope → treat as your own code failure (your core change broke the API).

## Triage of a red blocking gate

The decision is always made by an exit code, never by reasoning that a failure "looks unrelated".

**Build (1):** compile error in the change → attempt failed. Only exception: the core signature above.

**Lint (1):** violation on a line the run added or changed → attempt failed (run `lint` already in step 6 to
avoid wasting an attempt). Violations on older lines or in untouched files never fail the gate; they are counted in the output.
If the commit hook later rejects the commit because of old violations in a touched file, that is not yours to fix: STOP and ask.

**Unit tests (1):** take the failing ids from the output (their form: `PLATFORM_DIR/gates.md`).
1. Failing test is in a file the diff touches, or tests a type the diff changes → caused by the change: attempt failed. No further triage.
2. Otherwise rerun it alone once: `SK/scripts/unit-test WT --run T --only <id>`.
   - exit 0 → rerun the full `unit-test` once. Exit 0 → gate passes with label **FLAKY (<id>)**
     in `gates.md` and the PR (decision 13: never a clean pass). Exit 1 again → go to 3.
   - exit 1 → go to 3.
3. Base comparison (SDK-only scope; with core in scope STOP and ask instead):
   ```
   git -C WT worktree add --detach ~/.glia-mobile-loop/worktrees/T/base-sdk $(git -C WT merge-base HEAD <SDK_BASE>)
   SK/scripts/core-local ~/.glia-mobile-loop/worktrees/T/base-sdk CWT --run T          # only with local core
   SK/scripts/unit-test ~/.glia-mobile-loop/worktrees/T/base-sdk --run T --only <id>     # same mode as the failure: alone or full
   git -C WT worktree remove ~/.glia-mobile-loop/worktrees/T/base-sdk
   SK/scripts/build WT --run T                                                          # build output is shared: rebuild the ticket
   ```
   The base worktree shares the ticket's build output because the scripts infer the ticket from the
   path. Check free disk before (step 1.2 thresholds).
   - base fails the same way → **pre-existing**: STOP and ask the owner, with both log paths. Only the
     owner can accept it; record the decision in `state.md` → Owner decisions, and list it in the PR
     under Gates as "pre-existing, accepted by owner".
   - base passes → caused by the change: attempt failed.

Tests the platform knows to be order-dependent are listed in `PLATFORM_DIR/gates.md`. They still go
through the triage; knowing one does not make it green.

Never: skip, disable, delete or edit a test you did not write for this ticket; rerun more often than
stated above; change the test or lint configuration.

## Core unit tests

No shared script yet: follow `PLATFORM_DIR/gates.md` → Core unit tests.

## Snapshots (report only, decision 10)

`SK/scripts/snapshots WT --run T` → 0: report produced (counts, failing names, diffs in
`RUN/snapshot-artifacts/`); 3: reference images or the snapshot device's runtime unavailable → report "not run" with the printed reason;
4: could not run → report "not run (infrastructure)". It never blocks and never consumes an attempt.
- Never record or regenerate references; never commit to the snapshots repo.
- Failures in views the change touched: PR says "Snapshot references need updating in
  <SNAPSHOTS_REPO> (owner)" and lists them. Failures elsewhere: list them as observed.
