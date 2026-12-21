# Flow: bug (ticket mode, kind `bug`)

A bug is confirmed first and fixed second. Steps are the numbered ones in `SK/SKILL.md`; step 5 is
defined here. Detail for running scenarios: `SK/references/scenarios.md` → "Reproduction".

Order: 1 Preflight → 2 Read the ticket and its docs → 3 Worktrees and baseline → 4 Acceptance
criteria (draft, lenses, human gate) → **5a Suspected cause → 5b Reproduce** → 6 Implement + unit
tests → 7 Gates → 7b Diff review → 8 Simulator scenarios → 9 Verifier → 10 Verdict → (11).

In step 4 the `requirements` lens asks for the exact conditions under which the bug shows; what it
finds (`RUN/lenses/requirements.md`) is input for 5a.

No code is changed before step 5b has an outcome.

## Step 5a — Suspected cause

Read the code in `WT` (and `CWT`) along the path the ticket describes. Write `RUN/cause.md`:

- the suspected cause in two or three sentences, with `file:line` for the code that does it;
- the exact conditions that should trigger it (state, order of events, which side acts);
- what the visitor should see when it triggers, and what they see instead;
- how sure you are, and what else it could be.

This is a hypothesis, not a finding. It decides what the reproduction must drive.

## Step 5b — Reproduce

Write the reproduction as a scenario (`RUN/scenarios/T-repro`) that drives the conditions from
`cause.md` and whose `expect:` lines state the CORRECT behaviour. Record the step that encodes the
bug as `repro_step` in `state.md`. Run it on the untouched code, at most 2 runs, no `--retry`.

A reproduction scenario is a draft, so a failure exits 6, not 1. For this scenario only:

| Outcome | Meaning | Do |
|---------|---------|----|
| exit 6 (or 1) at `repro_step`, in either run | **reproduced**: the bug exists | record the step, the evidence path and the failure-log id; go to step 6. The scenario joins step 8 |
| exit 0 in both runs | **not reproduced** | STOP with the report below |
| exit 6 (or 1) at another step | the scenario is wrong, not a run of the bug | fix the scenario and rerun (does not count toward the 2); cannot be fixed → STOP with the report below |
| the conditions cannot be driven: a step is missing from the vocabulary | **cannot be driven** | STOP with the report below; name the missing step |
| exit 3 or 4 | environment | fix or STOP as in step 8; does not count toward the 2 |

The reproduction failure is expected and is not a defect of the harness: set its failure-log entry
with `SK/scripts/failure-log classify <id> sdk --reason "Reproduction of T on the unfixed code."`

### Not reproduced, or cannot be driven: STOP and report

Do not fix anything. There is no fallback to a unit-test-only fix. Write `RUN/not-reproduced.md`
from `SK/templates/not-reproduced-report.md`, show it, set `status: waiting-owner`, and end the
turn. The owner decides what happens next (for example: add the missing step to the harness, fix
from the suspected cause anyway, close the ticket, or ask the reporter for more).

The report must say which of the two it is: the bug did not show although the conditions were
driven, or the harness cannot drive the conditions. They need different decisions.

If the owner tells you to fix without a reproduction, record their words in `state.md` → Owner
decisions, write a unit test that fails for the suspected cause BEFORE the fix (exit 1 with an
assertion failure, not a compile error), then go to step 6. The PR must then contain, verbatim:
"Not reproduced on simulator; fixed from the suspected cause on the owner's decision; verified by unit test."

## After the fix

- Step 8 runs the reproduction scenario with the others. At `repro_step` it must now pass: exit 0.
  Exit 5 (passed only on a retry) counts as FAILED for this scenario, not FLAKY. A failure at
  `repro_step` (exit 6 or 1) means the fix did not work: the attempt failed. A failure at another
  of its steps is the draft rule of step 8: STOP and report.
- Step 10 adds one condition: the reproduction failed before the fix (step 5b) and passes now.
- When the run ends with a PR, ask the owner (AskUserQuestion) whether the reproduction scenario
  should join the suite. On yes, copy it to `SK/scenarios/<short-name>.scenario` with
  `status: unverified` and a header line naming the ticket. This is the one case where a run may
  add a file to `SK/scenarios/`; it never edits an existing one.
