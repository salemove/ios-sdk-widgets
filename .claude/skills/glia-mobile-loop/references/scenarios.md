# Scenarios (bug reproduction and step 8)

`SK` = this skill's folder, `WT` = the SDK worktree (`SK/scripts/repos T`), `RUN` = `SK/runs/T`, `n` = current attempt.
Vocabulary and file format: `SK/scenarios/README.md` (read it before writing a scenario).

## Runner

```
SK/scripts/scenario-run <scenario-name-or-path> WT --run T [--prepare] [--retry] [--video-on-failure] [--app <.app>] [--offline]
```

| Exit | Meaning | Loop does |
|------|---------|-----------|
| 0 | pass | continue |
| 1 | a verified scenario failed at an assertion | attempt failed (step 8) |
| 2 | usage | fix the call |
| 3 | something needed is missing: env, operator not ready | rerun step 1.3–1.4, fix or STOP; no verdict, no attempt used |
| 4 | infrastructure | retry once, then STOP; no verdict, no attempt used |
| 5 | passed only on retry | FLAKY: carried into the PR, never a clean pass |
| 6 | a draft scenario (`status: unverified`, and every scenario under `RUN/scenarios/`) failed | not a verdict on the code, no attempt used: STOP and report (step 8). For the bug flow's reproduction scenario: `SK/flows/bug.md` |

Output: `RUN/scenario/<name>/summary.md` (verdict PASS/FAIL/FLAKY, failing step) and
`RUN/scenario/<name>/attempt-<k>/` = runner TRIES, not loop attempts (`result.md` table,
`screenshots/<nn>-<side>-<step>.png`, `logs/`, video on failure). A new run may overwrite this
folder, so right after each run copy it:
`mkdir -p RUN/attempt-n/scenario && cp -R RUN/scenario/<name> RUN/attempt-n/scenario/`.

Operator failure artifacts (`RUN/operator/*.html|png`) may contain names and messages: use them
for diagnosis only, never in the PR.

## Mapping `[sim]` criteria (step 8.1)

Write `RUN/scenario-map.md`:

```
| # | Criterion (short) | Scenario | Asserting step(s) | Checkpoint screenshot(s) |
|---|-------------------|----------|-------------------|--------------------------|
| 1 | visitor sees reply | chat-basic | 6 expect: … | 06-visitor-… |
```

Rules:
- Every `[sim]` criterion is asserted by an `expect:` step or an operator assertion
  (`expect-message`, `expect-engagement-ended`, …), not only shown in a screenshot. If no step can
  assert it, the criterion cannot be `[sim]`: STOP and ask the owner (retagging changes approved criteria).
- Reuse an existing scenario when its steps already assert the criterion. Otherwise copy the closest
  one into `RUN/scenarios/T-<short>` (same file format) and edit it using only documented vocabulary.
- Use message texts unique to the run (include T and n): `expect-message` matches substrings and
  earlier messages.
- Authenticated scenarios: `SK/scripts/env-check --need jwt` first.
- Validate every new or draft scenario: `SK/scripts/scenario-run --dry-run <path-or-name>` (no worktree needed; `--dry-run all` checks every file in `scenarios/`)
  (0 = valid; otherwise fix the file). Vocabulary missing (a visitor segment, an operator command, a
  state the runner cannot read) → harness work: STOP and name exactly what is missing.
- Draft scenarios (`SK/scripts/scenario-status` lists them) are unproven: a failure in one exits 6,
  which is never an attempt. Prefer a verified scenario when one asserts the criterion.
- Never assert anything about GliaHub itself: operator steps only drive the visitor side.

## Running (step 8.2)

For each mapped scenario, one after another (one simulator, one operator):
`SK/scripts/scenario-run <name-or-path> WT --run T --prepare --retry --video-on-failure`, then copy the
folder (above). Stop at the first exit 1 (attempt failed; collect evidence for the report) unless the
remaining scenarios are cheap and would add information to the report.

On a failure, read `summary.md` → failing step; then that try's `result.md` row, the screenshot for
that step, `logs/`, the video, and operator artifacts named in the logs. These feed `report.md`.

## Reproduction (bug flow, step 5b)

The rules and the outcome table are in `SK/flows/bug.md`. The mechanics:

1. Write `RUN/scenarios/T-repro`: steps that drive the conditions from `RUN/cause.md`, and an
   `expect:` that states the CORRECT behaviour at the point the bug shows. Record its step number as
   `repro_step` in `state.md`. Give it `status: unverified`.
2. Validate it (`scenario-run --dry-run <path>`).
3. Check the code is untouched: `git -C WT status --porcelain` (and `CWT`) prints nothing; the
   baseline build from step 3.3 is current.
4. Run 1: `SK/scripts/scenario-run SK/runs/T/scenarios/T-repro WT --run T --prepare --video-on-failure`
   (no `--retry`). Copy `RUN/scenario/T-repro` to `RUN/repro/run-1/`.
5. Run 2 only if run 1 did not fail at `repro_step`. Copy to `RUN/repro/run-2/`.

A draft scenario that fails exits 6. Read `summary.md` for the failing step: at `repro_step` the bug
is reproduced; anywhere else the scenario is wrong.

After the fix the reproduction scenario runs in step 8 with the others and must exit 0. Exit 5
(passed only on retry) counts as FAILED for it: a retry pass is no proof an intermittent bug is gone.

Not reproduced, or the conditions cannot be driven: STOP and report with
`SK/templates/not-reproduced-report.md`. There is no automatic unit-test fallback; the owner decides.
