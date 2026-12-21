# Commit, push, draft PR (step 10, pass only)

`SK` = this skill's folder, `RUN` = `SK/runs/T`. Run `SK/scripts/repos T` first: it prints `BRANCH`,
`SDK_WORKTREE` (`WT`), `CORE_WORKTREE` (`CWT`), `SDK_REPO`, `CORE_REPO`, `SDK_BASE`, `CORE_BASE`,
`PROTECTED_BRANCHES` and `NEVER_STAGE`. Use those values; this file names no repo.
Repos with changes: `scope` from `state.md` (`core` → core only; `both` → core first, then the SDK).

## 1. Check before committing (each repo with changes)

- `git -C <wt> rev-parse --abbrev-ref HEAD` equals `BRANCH`, matches `^MOB-[0-9]+`, and is not
  one of `PROTECTED_BRANCHES`. Otherwise STOP.
- `git -C <wt> status --porcelain`: stage explicit paths only, `git -C <wt> add -- <path>…`. Never
  `add -A` / `add .`. Never stage: the `NEVER_STAGE` paths,
  anything from `runs/`, env or token files, files unrelated to the ticket.
- `git -C <wt> diff --cached --stat`: only what the ticket needs (code, tests, identifiers/hooks).

## 2. Commit (one commit per repo)

Match the repo's `git log` style:

```
<Imperative subject, ≤72 chars, no ticket prefix, no trailing period>

<Body, wrapped ~72: what changed and why, only when the subject is not enough.>

MOB-1234
```

- Write the message to `RUN/commit-msg-<repo>.txt` (`<repo>` = `SDK_REPO` or `CORE_REPO`), then `git -C <wt> commit -F <that file>`.
- Add the ticket line yourself.
- Append the attribution lines the session's system instructions require, if any; nothing else.
- The repo's commit hooks run (what they are: `PLATFORM_DIR/gates.md` → Commit hooks). Never `--no-verify`. A hook rejects
  for a reason in the change → fix it, rerun the affected gate, commit again. Reason outside the change → STOP.

## 3. Push

`git -C <wt> push -u origin <BRANCH>` — never `--force`/`--force-with-lease`, never another refspec.
Rejected (remote branch exists with other commits) → STOP and ask.

## 4. Draft PR(s)

Base = `SDK_BASE` (SDK) / `CORE_BASE` (core) without `origin/`. With a `base=` argument `SDK_BASE` is that
branch: check with `git -C WT merge-base --is-ancestor $(git -C WT merge-base HEAD <SDK_BASE>) origin/<base>`
after a fetch that `origin` has it and every commit the ticket started from; if not, STOP and name the branch to push.
Title = the commit subject.

Body (`RUN/pr-body-<repo>.md`): start from that worktree's `.github/PULL_REQUEST_TEMPLATE.md`
(the repos differ), fill it, then append the harness section from `SK/templates/pr-body.md`:
- Jira link `https://glia.atlassian.net/browse/T` where the template wants it.
- "What was solved?": 1–2 plain sentences.
- Checkboxes: tick only what is true (tested: unit tests added and gates green; logging: only if
  logging was added). A code-coverage section, when the template has one: leave the link as is.
- Screenshots section: the manual-step placeholder list (section 5).

Commands (`--draft` stays the first flag; `gh` takes the repo from the current directory):

```
cd CWT && gh pr create --draft --base <core base> --head <BRANCH> --title "<title>" --body-file RUN/pr-body-<CORE_REPO>.md
cd WT  && gh pr create --draft --base <SDK base> --head <BRANCH> --title "<title>" --body-file RUN/pr-body-<SDK_REPO>.md
```

Cross-repo (decision 2): create core first; put "Depends on: <core PR URL>" into the SDK body;
then add "SDK counterpart: <SDK PR URL>" to the core body file and
`gh pr edit <core PR URL> --body-file RUN/pr-body-<CORE_REPO>.md`.
Confirm with `gh pr view <url> --json url,isDraft` (must be `true`). Record the URLs in `state.md`.

Never `gh pr ready`, `gh pr merge`, review requests, labels that trigger automation, or Jira edits.

## 5. Evidence images: the one manual step

What is possible today, honestly:
- GitHub has no public API and no `gh` command to attach an image to a PR body or comment; the
  browser's drag-and-drop uses an internal upload endpoint. `gh` cannot do it.
- `gh gist create` refuses binary files. Pushing PNGs into a gist over git works, but secret gists are
  readable by anyone with the URL and live on a personal account: not acceptable for company test
  data without the owner's decision.
- Committing images to the product repo (any branch) or adding release assets pollutes the product
  repo: not done.
- A dedicated private evidence repo in the org would work (push PNGs, link blob URLs with `?raw=true`;
  they render for people with access). Not set up: owner decision.

So, by default:
1. The PR body's Screenshots section lists each checkpoint image as
   `<!-- OWNER: drag runs/T/attempt-n/scenario/<name>/attempt-<k>/screenshots/<file>.png here -->`
   plus the criterion it proves. Use paths relative to the skill folder (no home directory in a PR).
2. After creating the PR, print in chat, under the heading **MANUAL STEP — add screenshots to the PR**:
   the PR URL, the absolute paths (one per line), and `open <folder>` to show them in Finder.
   The PR stays a draft; the owner drags the images in before marking it ready.

Which images: the checkpoints in `scenario-map.md` from the try that passed (normally ≤6). Never the
failure video, never operator failure artifacts (`runs/T/operator/`). Before listing an image, look
at it: it must show only harness test data.
