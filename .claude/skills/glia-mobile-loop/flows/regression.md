# Flow: regression

Checks one branch with the scenarios that exist. It changes no code, opens no PR and touches no
Jira ticket. There is no implementer, no criteria gate and no verifier: pass and fail come from
scenario exit codes only, and you never re-label them.

Input: `$ARGUMENTS` is `regression <branch>`, a branch that exists on `origin` (for example
the SDK base branch or `release/4.0.0`). Anything else: STOP and ask.

| Name | Value |
|------|-------|
| `B` | the branch as typed |
| `N` | `B` with every character outside `A-Z a-z 0-9 . _ -` replaced by `-` (`release/4.0.0` → `release-4.0.0`) |
| key | `regression-N`: the lock name and the worktree folder |
| `WT` | `SDK_WORKTREE` from `SK/scripts/repos regression-N` after R2 (`worktree-create` also prints it) |
| `RUN` | `SK/runs/regression/<today>-N/` (`<today>` as `YYYY-MM-DD`); the run name for `--run` is `regression/<today>-N` |

The build is tested as the branch has it: its own Core pins, no local Core. `core=local` is not
supported in this mode: STOP and say so.

`abort`: release the lock, offer `SK/scripts/worktree-remove regression-N`, end.

## R1 — Preflight

SKILL.md step 1 with the key in place of the ticket (lock, disk, `SK/scripts/env-check`, operator
check with `--run-dir RUN`). Create `RUN/state.md` from the template with `mode: regression`,
`platform:`, the branch and the key.

## R2 — Worktree

`SK/scripts/worktree-create regression-N --detached --base origin/B`. No branch is created: the
worktree is checked out detached at the tip of `origin/B`. Exit 1: the worktree has local changes
from an earlier run; STOP and offer `worktree-remove regression-N`. 3: the branch does not exist on
`origin`; STOP. 4: retry once, then STOP.

## R3 — App hooks

Scenarios need the test app's hooks on the branch under test (grep `WT/<TEST_APP_DIR>` for
`harness_engagement_state`; `TEST_APP_DIR` from `SK/scripts/repos`). Missing: STOP with "branch `B` does not have
the test app hooks, so no scenario can run on it". Never add the hooks yourself: the build would no
longer be the branch.

## R4 — Build

`SK/scripts/build WT --run regression/<today>-N` (timeout 600000 ms). Exit 1 is already a result:
write `RUN/report.md` with "REGRESSION: `B` does not build", the first errors and the log path, and
go to R6. Exit 3 or 4: environment; retry once, then STOP.

## R5 — Run the scenarios

`SK/scripts/regression-run WT --name N --ref B`, in the background (a full run takes 15 to 30
minutes; you are told when it exits, do not poll). It runs the verified scenarios first, then the
drafts, each with a fresh install, one retry and video on failure, and writes `RUN/report.md`.

| Exit | Verdict | Do |
|------|---------|----|
| 0 | PASS: every verified scenario passed first time | R6 |
| 5 | FLAKY: a verified scenario passed only on its retry | R6; name those scenarios |
| 1 | FAIL: a verified scenario failed, also on its retry | R6 |
| 4 | INCOMPLETE: infrastructure kept a verified scenario from giving a result | rerun R5 once; if it is 4 again, R6 and say the build was not judged |
| 3 | NOT RUN: environment not ready | fix what the message names (SKILL.md step 1.4 for the operator) and rerun R5, or STOP |
| 2 | usage | fix the call |

A failed draft never changes the verdict.

## R6 — Report

Show the verdict line and both tables of `RUN/report.md`. For every failed or flaky scenario, read
its `summary.md`, the failing step's screenshot and the lines of `logs/app.log` around that step's
`=== … harness: …` marker, then say in one or two sentences what the evidence shows. If you know the
cause better than the failure log's first guess, correct it with `SK/scripts/failure-log classify`
(SKILL.md → Failure log). The decision on each entry is the owner's: name the ids, never set a decision.
Do not fix anything and do not propose a patch unless asked.

Run `SK/scripts/run-cost regression/<today>-N` and put its Total line into `state.md` and your message.

## R7 — End

Set `status: done` in `RUN/state.md`, release the lock, offer (do not run)
`SK/scripts/worktree-remove regression-N`. End with the verdict, the report path and the cost.

## What this mode does not do

- Unit tests, lint and snapshots: it runs scenarios only.
- Decide about drafts: a draft's result is shown, never counted. Coverage grows as the owner promotes drafts (`SK/scripts/scenario-status`).
- Run on a branch without the test app hooks (R3).
