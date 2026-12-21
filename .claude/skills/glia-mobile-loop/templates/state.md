# glia-mobile-loop state — MOB-XXXX

<!-- Source of truth for resuming. Update at the end of every step and before every STOP.
     Non-secret values only: never env values or tokens. -->

status: running            # running | waiting-owner | done | stopped | aborted
mode:                      # ticket | regression
platform:                  # ios | android (scripts/platform)
core_mode:                 # local | released
step: 1                    # 1–11 (also 7b), the step to do next (or the one waiting)
attempt: 0                 # 0 before step 6, then 1–5
question:                  # when waiting-owner: the exact question / fix asked for
updated:                   # ISO time
cost:                      # Total line of runs/MOB-XXXX/cost.md, refreshed at every STOP and at the end

## Ticket
kind:                      # task | bug, from the ticket's issue type (ticket mode)
scope:                     # sdk | core | both
slug:
summary:

## Worktrees (from ~/.glia-mobile-loop/worktrees/MOB-XXXX/meta)
branch:                    # MOB-XXXX-slug, same name in both repos
sdk_worktree:
sdk_base:                  # SDK_BASE from scripts/repos, or the base= argument
core_worktree:
core_base:
core_mode:                 # local (core-local --status)
baseline_build:            # exit code + log path

## Criteria
lenses:                    # ISO time the six ran; files in runs/MOB-XXXX/lenses/ (a lens without a result: name it)
lens_questions:            # questions asked at the gate and the owner's answers, or none
criteria_approved:         # ISO time; file runs/MOB-XXXX/criteria.approved.md
unit_tests:                # criterion # -> Target/Class/testMethod
#  3 -> <test id, e.g. Target/FooTests/testBar>
scenarios:                 # see runs/MOB-XXXX/scenario-map.md

## Bug reproduction (bugs only)
repro_scenario:            # runs/MOB-XXXX/scenarios/MOB-XXXX-repro
repro_step:
suspected_cause:           # runs/MOB-XXXX/cause.md (written before reproducing)
repro_result:              # reproduced (run k, step s) | not reproduced (2 runs) | cannot be driven (missing step) | n/a
unit_test_failing_before_fix:   # only when the owner said to fix without a reproduction: test id + log path of the exit-1 run

## Core unit-test command (core in scope; confirmed once)
core_test_command:

## Owner decisions
<!-- - <ISO time> <decision, verbatim where possible> -->

## History
| Attempt | Gates | Diff review | Scenarios | Verifier | Verdict | Report |
|---------|-------|-------------|-----------|----------|---------|--------|

## Result
pr_core:
pr_sdk:
manual_step_done:          # owner confirms screenshots were added (optional)
