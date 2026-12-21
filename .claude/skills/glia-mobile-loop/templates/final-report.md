# MOB-XXXX — stopped after 5 failed attempts

<!-- runs/MOB-XXXX/final-report.md. Written at step 11. Short: the owner reads this first. -->

Date: <ISO time>
Status: nothing committed, nothing pushed. Worktrees and branch left in place.

## Summary
<≤5 lines: what the ticket needs, how far the loop got, the blocking problem in one sentence.>

## Attempts
| # | Failed at | Cause (hypothesis) | Fix tried | Report |
|---|-----------|--------------------|-----------|--------|
| 1 | | | | runs/MOB-XXXX/attempt-1/report.md |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |

## Where it stands
- Branch: `MOB-XXXX-<slug>` (<SDK_REPO>[, <CORE_REPO>])
- Worktrees: `<SDK_WORKTREE>`[, `<CORE_WORKTREE>`] (from `scripts/repos MOB-XXXX`)
- Approved criteria: runs/MOB-XXXX/criteria.approved.md
- Closest attempt: <n> — <which criteria passed, which did not>
- Bug reproduction: <reproduced / not reproduced / n/a>

## What I think is needed
<one of: a different approach (describe), an owner decision (state it as a question), harness work
(name the missing segment / command / selector), more information on the ticket (what exactly).>

## Evidence index
- Gates: runs/MOB-XXXX/attempt-*/gates.md
- Scenarios: runs/MOB-XXXX/attempt-*/scenario/
- Verifier: runs/MOB-XXXX/attempt-*/verifier.md

## Cleanup (only if you will not continue from this branch)
`<skill>/scripts/worktree-remove MOB-XXXX --force` — deletes the worktrees, the uncommitted work in
them, the local branch and the derived data; keeps runs/MOB-XXXX/.
