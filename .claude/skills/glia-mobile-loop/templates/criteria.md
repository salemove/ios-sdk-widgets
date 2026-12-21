<!--
Template for runs/<T>/criteria.md (PLAN.md section 7). Write ONLY the block below the line into the
file; drop this comment.

Rules:
- Title line: "<T> — <ticket summary in ≤8 words>".
- At most 8 numbered lines. One behaviour per line. Plain language, "When …, then …".
- Every line starts with a tag:
    [sim]    asserted by a simulator scenario step (visitor or operator side)
    [unit]   asserted by a unit test (logic not observable on the simulator, error paths, timing)
    [manual] needs a person (real camera/microphone, push, devices); listed in the PR, not verified
- Observable outcome only: no implementation detail, no file names, no "should probably".
- Bugs: line 1 states the correct behaviour that the bug breaks.
- End with exactly one "Not covered:" line (simulator limits, out-of-scope parts, assumptions on a vague ticket,
  and lens findings that are real but outside this ticket; SK/references/lenses.md).
- Vague ticket: write your best reading; put what you assumed into "Not covered:" as "Assumed: …".
-->

MOB-1234 — Operator reconnect keeps visitor video
1. [sim]  When the operator reconnects during a video call, then the visitor's own video is still shown.
2. [sim]  When the operator reconnects, then the call timer keeps running.
3. [unit] When reconnect fails, then the call ends with the standard error alert.
Not covered: real camera output (simulator).
