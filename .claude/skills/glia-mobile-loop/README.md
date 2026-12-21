# glia-mobile-loop

A Claude Code skill for the Glia mobile SDKs. It proves things end to end: the visitor in the test
app on a simulator or emulator, a real operator in GliaHub. The flow, scenarios, operator and runner
are platform-neutral; each platform's tooling is isolated in `platforms/<name>/` and chosen from the
repo the skill is used in (`platforms/README.md`). Set up today: iOS. The SDK repo is detected from the checkout the skill is used in; what cannot be
detected (Core repo, base branches) is in `platforms/<name>/repos.conf`; `scripts/repos` prints both.
Two modes:

| Command | What it does |
|---------|--------------|
| `/glia-mobile-loop MOB-1234` | ticket mode: implements the ticket and opens a verified DRAFT pull request. It reads the issue type itself. For a Bug it first finds the suspected cause and reproduces the bug to confirm it exists; not reproduced → it stops and reports to you |
| `/glia-mobile-loop regression <branch>` | checks a branch with the scenarios that exist; changes no code |

Before you see the criteria, six read-only agents challenge the draft, one lens each: requirements
(with the ticket's Confluence docs), code and architecture, variants, failure paths, regression risk
and testability. Their findings are folded in, so you review only the refined criteria. The written
code is reviewed once more against the architecture, best practice and thread safety before any
scenario runs (`references/lenses.md`).

You approve the acceptance criteria once; the rest runs on its own and stops to ask only when it
must. It never merges, never marks a PR ready, never changes Jira. GliaHub is used as a tool to
drive the visitor side; nothing about GliaHub itself is tested.

The original design and decisions: `PLAN.md` (written when this was called glia-mobile-loop). The shared
rules and steps: `SKILL.md`. One file per flow: `flows/`.

## Setup checklist (once per Mac)

1. `mkdir -p ~/.glia-mobile-loop && cp env.example ~/.glia-mobile-loop/env && chmod 600 ~/.glia-mobile-loop/env`,
   then fill in site id, queue id (dedicated harness site/queue on beta), `GLIA_HARNESS_CORE_PATH`
   (your checkout of the Core repo; the harness only makes worktrees from it), and `GLIA_HARNESS_JWT_SCRIPT`
   if you want authenticated scenarios. Check with `scripts/env-check --need core`.
2. `scripts/chrome-start`, log into GliaHub (beta) in that window once, keep one hub tab open, set
   yourself Available. `operator/operator check` must print `STATE=ready`.
   Allow camera and microphone for GliaHub in that Chrome window (the site settings next to the
   address bar): without them an accepted audio or video call never connects.
3. `cd operator && npm ci`.
4. GliaHub selectors were calibrated on beta on 2026-12-10. If live operator steps fail with exit 4,
   the hub UI changed: recalibrate (`operator/README.md` → Selector calibration).
5. Self-check: `scripts/scenario-run selftest-offline <an SDK worktree>`.
6. Tools on PATH: `gh` (logged in), `acli` (logged in), Node, and the platform's tools (iOS: Xcode with an iOS simulator runtime).
7. Free disk: about 3 GB per ticket (derived data). The loop stops under 8 GB free.

## Using it

- `/glia-mobile-loop MOB-1234` — start, or resume after an interruption (state in
  `runs/MOB-1234/state.md`). Bug or task is taken from the ticket's issue type; you see it with the
  criteria and can change it there.
- Add `base=<branch>` to start the ticket from another branch than the default base (for example
  one that has the test app hooks before they are merged). `base=origin/<name>` is the remote
  branch; `base=<name>` is your local branch as it is now. The draft PR is opened against it.
- Add `core=released` to run against the Core pinned on the base branch instead of a local checkout.
- `/glia-mobile-loop MOB-1234 abort` — stop the run and release the lock.
- One ticket at a time (`~/.glia-mobile-loop/lock`).
- After the PR is opened: drag the listed screenshots into the PR (the one manual step), then
  remove the worktrees when you no longer need them: `scripts/worktree-remove MOB-1234`.

Where things land: worktrees in `~/.glia-mobile-loop/worktrees/<T>/`, derived data in
`~/.glia-mobile-loop/dd/<T>`, evidence and reports in `runs/<T>/` (git-ignored, kept after cleanup).

What to look at afterwards:

- `runs/<T>/cost.md` — tokens and API list-price cost of the run, per phase and per subagent. Written
  by the scripts themselves.
- `failures/README.md` — the failure log: every failed scenario try, with what failed, the likely
  cause and screenshots. You set the decision on each entry (`scripts/failure-log decide`).
- `scripts/scenario-status` — which scenarios are verified, which are drafts, and their live history.

## Exporting

Copy the whole folder into another repo's `.claude/skills/glia-mobile-loop/` (or `~/.claude/skills/`).
Nothing outside the folder is needed except `~/.glia-mobile-loop/env` and the tools above. Do not copy
`runs/` or `operator/node_modules/`. Keep the folder name `glia-mobile-loop`: the skill's tool permissions
match `*/glia-mobile-loop/scripts/*`.

## Layout

| Path | What |
|------|------|
| `SKILL.md` | shared rules and the numbered steps |
| `flows/` | ticket mode: `bug.md` and `task.md` (chosen from the issue type); `regression.md` |
| `failures/` | the failure log (git-ignored) |
| `references/` | detail read on demand: gates, scenarios/reproduction, commit/PR |
| `templates/` | criteria, state, attempt report, final report, not-reproduced report, PR body, verifier prompt |
| `scripts/` | gates and setup (`scripts/README.md`) |
| `operator/` | GliaHub operator CLI (Playwright over CDP) |
| `platforms/` | one folder per platform; `platforms/README.md` is the contract, `platforms/ios/` the iOS setup (gates, simulator, XCUITest runner, fake camera, app hooks) |
| `scenarios/` | platform-neutral scenario files |
