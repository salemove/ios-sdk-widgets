# operator/ — GliaHub operator commands (phase 4)

Node + Playwright (`playwright-core` 1.65.2, no browser download) attached over CDP to the
owner's dedicated operator Chrome. The CLI drives GliaHub on beta as the operator: it checks
readiness, accepts an engagement, sends/expects chat messages and ends the engagement.

```
operator/operator <command> [args] [--run-dir <dir>] [--timeout <seconds>]
# same as: node operator/cli.mjs <command> ...
```

Setup once: `cd operator && npm ci`.

## Configuration

| Variable | Required | Default | Meaning |
|----------|----------|---------|---------|
| `GLIA_HARNESS_CDP_URL` | yes | — | Chrome debugging endpoint, e.g. `http://127.0.0.1:9222` |
| `GLIA_HARNESS_HUB_URL` | no | `https://app.beta.glia.com/` | GliaHub URL (the test suite points it at the mock) |
| `GLIA_HARNESS_ENV_FILE` | no | `~/.glia-mobile-loop/env` | File read when the variables above are not in the environment |

Values in the process environment win over the env file. Only these two keys are read from the
file (simple `KEY=VALUE` lines, `#` comments, optional quotes). Nothing from the file is printed
except the CDP `host:port`.

## Starting the operator Chrome (owner, once per session)

```
/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome \
  --remote-debugging-port=9222 --user-data-dir="$HOME/.glia-mobile-loop/chrome-profile"
```

A non-default `--user-data-dir` is required (Chrome 136+ ignores the debugging port on the
default profile). Log into https://app.beta.glia.com once in that window; the login persists in
the profile. Keep one GliaHub tab open.

## Commands

| Command | What it does | Default timeout |
|---------|--------------|-----------------|
| `check` | Reports the operator state. Never changes it. | 15 s |
| `accept [--media chat\|audio\|video]` | Waits for an incoming request, clicks Accept, waits for the engagement view. `--media` additionally asserts the request's media type (UNVERIFIED wording). Refuses with exit 12 if the operator is unavailable. | 60 s |
| `send "<text>"` | Types into the composer, sends, asserts the text appears in the transcript. | 15 s |
| `expect-message "<text>"` | Asserts the text appears in the transcript (substring match). | 30 s |
| `end` | Clicks End, confirms the dialog if one appears, asserts the engagement ended. | 20 s |
| `expect-engagement-ended` | UNVERIFIED. Asserts the operator view shows the engagement as ended (visitor ended it). | 30 s |
| `expect-visitor-audio --tone <file>` | Verified live 2026-12-18. Proves sound travels visitor → operator: waits for the visitor's audio stream, listens 1.5 s, plays the file (a 1 kHz tone) on the Mac's speakers, listens 2 s more; passes when that pitch is heard only while the tone plays. Reads the hub page's RTCPeerConnections through the debugger. Unmutes the Mac for the tone and restores the mute. | 30 s |
| `set-available` / `set-unavailable` | UNVERIFIED. Changes operator status. Recovery only; `check` never calls them. | 15 s |
| `screenshot <name>` | Full-page screenshot of the hub tab to `<run-dir>/operator/<name>.png`. | 15 s |
| `inspect [label]` | Selector-calibration dump (see below). | 30 s |

`--timeout` is the main wait of the command (e.g. how long `accept` waits for a request).
Structural elements that must already be on screen (composer, end button, availability control)
are waited for at most `min(timeout, 10 s)`. All waits are Playwright auto-waits; there are no
fixed sleeps. `--run-dir` defaults to `../runs/_adhoc` (relative to this folder).

Use unique message texts per run (e.g. include the run id): `expect-message` passes on the first
transcript element containing the text, including earlier messages.

## Output

One result line on stdout, `KEY=value` pairs, values with spaces are double-quoted:

```
STATE=ready RESULT=ok CMD=check CDP=127.0.0.1:9222
RESULT=ok CMD=send CDP=127.0.0.1:9222
RESULT=assertion_failed CMD=expect-message CDP=127.0.0.1:9222 REASON="message not seen in the transcript within 30s"
RESULT=selector_failed CMD=send CDP=127.0.0.1:9222 SELECTOR=chatComposer REASON="chat composer (is an engagement active?) not found"
DOM=/…/runs/MOB-1234/operator/send-chatComposer-2026-12-08T16-44-14-834Z.html
SCREENSHOT=/…/runs/MOB-1234/operator/send-chatComposer-2026-12-08T16-44-14-834Z.png
```

`check` always starts with `STATE=` — one of `chrome_unreachable`, `not_logged_in`,
`unavailable`, `ready`, or `unknown` (selector/env/internal failure: see `RESULT`). Notes (rare)
go to stderr as `note: …`. URLs are printed as host + path only (no query or fragment).

## Exit codes

| Code | `RESULT` | Meaning | Caller should |
|------|----------|---------|---------------|
| 0 | `ok` | Success (`check`: ready) | continue |
| 1 | `internal` | Unexpected error in the CLI (artifacts saved) | report a harness bug |
| 2 | `usage` | Bad command line | fix the call |
| 3 | `assertion_failed` | The expected thing did not happen in time (no request, message not seen, engagement not ended). Artifacts saved. | fail the scenario |
| 4 | `selector_failed` | UI not as `selectors.mjs` expects. Artifacts saved. | stop; repair the selector |
| 10 | `chrome_unreachable` | Nothing answers CDP at `GLIA_HARNESS_CDP_URL` | stop, ask the owner to start Chrome |
| 11 | `not_logged_in` | Hub tab is on the login / SSO flow | stop, ask the owner to log in |
| 12 | `unavailable` | Logged in, operator status unavailable (`check`, `accept`) | stop, ask the owner (or `set-available`) |
| 13 | `env_problem` | `GLIA_HARNESS_CDP_URL` not set, hub page failed to load, or `npm ci` not run | stop, fix the environment |

Codes 10-13 are environment problems: the scenario did not run, it did not fail.

## Browser etiquette (verified)

- Attaches with `chromium.connectOverCDP`; on exit calls `browser.close()`. Verified with
  playwright-core 1.65.2 / Chrome 158 (test/run.sh, section 17): on a CDP-attached browser this only
  drops the connection. Chrome keeps running, every pre-existing tab stays open, and a tab the
  CLI opened stays open too.
- Attaches with `noDefaults: true`: without it Playwright changes the owner's default context
  (redirects the profile's downloads into a Playwright temp dir via `Browser.setDownloadBehavior`,
  enables focus and media emulation). With the default settings a stray
  `playwright-artifacts-*` dir was occasionally left in `$TMPDIR`; now the CLI passes its own
  `glia-operator-*` artifacts dir and deletes it on exit (test/run.sh asserts nothing is left).
- Reuses the first tab whose origin is the hub's. Opens a tab only if none exists, and leaves
  it open. Never navigates or reloads an existing hub tab (an engagement may be in progress).
- Action commands (`accept`, `send`, `expect-message`, `end`, `set-*`) bring the hub tab to the
  front (background tabs may be throttled). `check`, `screenshot`, `inspect` do not.
- Never closes pages, contexts or windows; never touches Chrome processes.

## Failure artifacts and privacy

On `assertion_failed`, `selector_failed` and `internal`, the CLI saves to `<run-dir>/operator/`:
`<cmd>-<selector or status>-<timestamp>.html` (DOM of the hub tab incl. child frames) and `.png`
(full-page screenshot), and prints their paths as `DOM=` / `SCREENSHOT=`. These files can contain
operator and visitor data (names, messages). They stay local under `runs/`, which is git-ignored;
never attach them to a PR or ticket. Use the checkpoint screenshots for evidence instead.

## Selectors

All GliaHub selectors are in `selectors.mjs`. Each says what it targets and whether it is
VERIFIED against the live page. Status on 2026-12-10:

| Selector | Status |
|----------|--------|
| `LOGIN_PATH_PATTERN`, `loginForm` | VERIFIED on https://app.beta.glia.com/login and /account |
| `appShell` (logged-in marker: a navigation landmark) | UNVERIFIED (verified only that the login page has none) |
| `availabilityIs` | VERIFIED for `available`; `unavailable` derived from the same markup, not seen live |
| `availabilityControl`, `availabilityOption` (used only by `set-available` / `set-unavailable`) | UNVERIFIED |
| `acceptButton`, `incomingRequest` | VERIFIED (chat request) |
| `MEDIA_TEXT` (`accept --media`) | UNVERIFIED |
| `chatComposer`, `transcript` | VERIFIED (no Send button on the live hub: Enter sends) |
| `sendButton`, `callControls` | UNVERIFIED |
| `endEngagementButton` | VERIFIED |
| `endConfirmButton`, `engagementEndedMarker` | UNVERIFIED |

## Selector calibration

Needs the owner: operator Chrome running and logged into GliaHub on beta (sections above), and
the harness site/queue configured so the simulator can queue a chat. Then, in one pass:

1. `operator/operator check` — must print `STATE=unavailable`, `STATE=ready` or
   `STATE=unknown` (selector problem), not `chrome_unreachable` / `not_logged_in`.
2. Dump each UI state with `inspect <label> --run-dir ../runs/_calibration`. The owner (or the
   agent through the harness) puts the hub into each state first:
   - `idle-unavailable` and `idle-available` (owner toggles the status by hand once);
   - `incoming` (a chat queued from GliaTestApp is ringing; do not accept yet);
   - `engaged` (accepted; the visitor has sent one message; the operator has sent one);
   - `end-confirm` (End clicked, confirmation shown, if there is one);
   - `ended` (after the engagement ended);
   - optionally `incoming-audio`, `incoming-video`, `call-connected` for phase 7.

   Each dump writes `inspect-<label>-<ts>.json` (URL, title, per-frame aria tree, every element
   with its tag/role/id/name/data-testid/aria-label/aria-checked/placeholder/text/visibility),
   `.aria.txt` (role tree only), `.html` and `.png`.
3. Update `selectors.mjs` from the dumps: prefer `getByRole(…, { name })`, then
   `getByTestId`, then stable ids; avoid CSS structure. Change `UNVERIFIED` to
   `VERIFIED <date> (<page>)` for each selector confirmed. Note if GliaHub renders the relevant
   UI inside an iframe (locators then need `page.frameLocator(…)`).
4. Make `test/mock-hub.html` match the new selectors and run `npm test` (must stay green).
5. Live proof (phase 4 "done when"): `check` in each of the four states, then queue a chat
   from the simulator and run `accept`, `send`, `expect-message`, `end`.

## Tests

`npm test` (= `sh test/run.sh`) starts its own throwaway headless Chrome on a free port with a
temporary profile, plus a mock hub (`test/mock-server.mjs` + `test/mock-hub.html`, whose markup
mirrors the best-guess selectors), runs every command, and kills only that Chrome PID afterwards.
It proves command logic, exit codes, timeouts, failure artifacts, env-file loading and
disconnect-without-close; it does not prove the live selectors.

- `LIVE_LOGIN=1 npm test` also runs `check` against the real beta login page (expects `not_logged_in`).
- `KEEP_TEST_DIR=1` keeps the temp dir with artifacts; `CHROME_BIN=…` overrides the Chrome path.

Files: `cli.mjs` (entry, output, exit codes), `selectors.mjs`, `lib/env.mjs` (config),
`lib/session.mjs` (CDP, hub tab, login detection, artifacts), `lib/commands.mjs`,
`lib/errors.mjs` (exit codes), `operator` (shell wrapper).
