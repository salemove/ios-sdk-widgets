# Flow: task (ticket mode, kind `task`)

A Jira ticket that is not a bug becomes a verified draft PR. Steps are the numbered ones in `SK/SKILL.md`.

Order: 1 Preflight → 2 Read the ticket and its docs → 3 Worktrees and baseline →
4 Acceptance criteria (draft, lenses, the only human gate) → 6 Implement + unit tests → 7 Gates →
7b Diff review → 8 Simulator scenarios → 9 Verifier → 10 Verdict → (11 after attempt 5 fails).
There is no step 5.

Notes for this kind:

- The kind comes from the ticket's issue type (SKILL.md → Mode). A Bug ticket is here only when the
  owner chose "Treat as task" at the criteria gate.
- No `[sim]` criterion at all: step 8 still runs the nearest verified scenario as a regression check,
  and says in `scenario-map.md` why that one.
- A scenario written for this ticket lives in `RUN/scenarios/` and is a draft by definition. A
  failure at one of its steps is exit 6 (step 8): STOP and report; do not spend an attempt on it.
