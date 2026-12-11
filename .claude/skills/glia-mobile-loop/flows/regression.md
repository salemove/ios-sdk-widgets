# Flow: regression

NOT BUILT YET. The owner will describe the scope later. If this mode is invoked: STOP and say
"regression mode is not defined yet; its scope is an open to-do", then end the turn. Do not improvise it.

What is already decided (2026-12-10), so the later design starts from it:

- It checks a build; it changes no code. No implementer, no criteria gate, no verifier: pass and
  fail come from scenario exit codes only.
- It runs the verified scenarios (`SK/scripts/scenario-status`), as many as exist; coverage should
  grow as far as possible. Drafts may run too, but a draft's failure never counts against the build.
- Every failure goes to the failure log; nothing is retried away or relabelled. The owner reviews
  the log and decides.
- The operator side is a tool only. It runs on the owner's machine against the live beta backend.

Still open: what a run takes as input (branch, tag, Core version) and how that build is prepared;
which flows get scenarios first; the shape of the run report; where the run folder lives
(proposed: `runs/regression/<date>-<build>/`).
