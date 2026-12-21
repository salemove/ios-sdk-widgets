# scenarios/ — platform-neutral scenario files

One file per scenario, `<name>.scenario`, plain text. Nothing in a file is iOS-specific: an
Android platform can run the same files. `scripts/scenario-run` turns each step into a deeplink, an
operator command or a visitor segment, and the platform's driver executes it (`platforms/README.md`).
The iOS column below is the iOS implementation, `platforms/ios/uitests/` (XCUITest).

Run one: `scripts/scenario-run <name> <worktree> [--run <TICKET>] [--retry] [--video-on-failure] [--prepare]`.
Check all files without running: `scripts/scenario-run --dry-run all`.

## Format

```
# Comment lines start with "#". A header comment says what the scenario proves.
title: Visitor chats with an operator; the operator ends the chat
status: unverified            # verified | unverified (draft: never run green live)

visitor: start chat
expect: state queued
operator: accept within 60s
expect: message from operator "Hello {run}"
```

- One step per line: `<side>: <words>`. Sides: `visitor` (act as the visitor), `expect`
  (assert what the visitor sees), `operator` (act/assert in GliaHub), `mock` (self-test only).
- Text arguments in double quotes. `{run}` becomes a per-run token (`<TICKET>-<HHMMSS>`), so
  message texts are unique per run (the operator's `expect-message` matches earlier messages too).
- Suffixes: `within <N>s` overrides the step's timeout; `if shown` makes a UI step best-effort
  (no failure when the element never appears).
- A trailing `# comment` outside quotes is ignored.
- Steps run strictly in order; the first failing step ends the attempt (later steps: "not run").
- Needs are derived: an `operator:` step needs a ready operator (`operator check`), `visitor:
  authenticate` needs `GLIA_HARNESS_JWT_SCRIPT`, `mock:` needs `--offline`.

## Vocabulary and iOS mapping

Visitor actions (`visitor:`):

| Step | Meaning | iOS |
|------|---------|-----|
| `start chat\|audio\|video\|secure_messaging` | start an engagement of that kind (any other word is passed on as the kind, e.g. `start fax` to test the error path) | deeplink `gliatestapp://engagement/start?kind=…` |
| `end engagement` | end through the SDK API | deeplink `engagement/end` |
| `end engagement from ui` | tap End in the chat/call header, confirm | XCUITest `endEngagementUI` (`header_end_button`, `alert_positive_button`) |
| `clear session` | clear visitor data | deeplink `session/clear` |
| `authenticate` | authenticate with a JWT from the owner's script | `scripts/jwt` → deeplink `auth/authenticate?token=…` (token never logged) |
| `authenticate without token` | authenticate with no token (error path) | deeplink `auth/authenticate` |
| `deauthenticate` | de-authenticate | deeplink `auth/deauthenticate` |
| `open settings` / `close settings` | the test app's settings screen | deeplink `widgets/settings` / XCUITest `closeSettings` |
| `send "<text>"` | type and send a chat message; passes when the visitor's own bubble shows it | XCUITest `sendChatMessage` (`chat_textView`, `chat_sendButton`, `chat_message_visitor_<n>`) |
| `start secure_messaging from ui` | open Secure Messaging with the test app's own button. Use it when the next step must follow within a second or two: the deeplink form costs a visitor driver start (about 4 s) before the next UI step | XCUITest `tapElement` (`main_secure_messaging_button`) |
| `send secure message "<text>"` | type on the Secure Messaging welcome screen, close the keyboard, tap Send. Does not check the result: follow it with `expect: screen secure_message_sent` | XCUITest `sendSecureMessage` |
| `tap check messages` | tap "Check Messages" on the Secure Messaging welcome screen or on the "message sent" screen; opens the secure transcript | XCUITest `tapCheckMessages` (`secureConversations_confirmationCheckMessages_button`, `secureConversations_welcomeCheckMessages_button`) |
| `wait <N>s` | the visitor does nothing for N seconds. Only for behaviour that depends on time on a screen, e.g. unread secure messages are marked as read after 6 s in the transcript (`wait 8s`) | XCUITest `wait` |
| `close engagement screen` | close the chat/call screen, or any Secure Messaging screen (welcome, "message sent", transcript) | XCUITest `closeEngagementUI` (`header_close_button`) |
| `tap alert positive\|negative\|close` | tap a button of the SDK alert shown. The words are the SDK's identifiers, not the button's meaning: in the Leave Current Conversation dialog "Stay" is `positive` and "Leave" is `negative` | XCUITest `tapAlertButton` (`alert_positive_button`, …) |
| `submit survey` / `dismiss survey` | survey buttons | XCUITest (`survey_submit_button` / `survey_cancel_button`) |
| `tap survey option "<label>"` | tap a survey answer by its visible label, or by the end of it (option buttons read "Unselected: No"); the first match is tapped, so pick a label that is unique on the screen | XCUITest `tapSurveyOption` |
| `accept open url dialog` | dismiss the system "Open in …?" dialog (normally automatic) | XCUITest `acceptOpenURLDialog` (SpringBoard `Open`) |
| `screenshot <name>` | extra checkpoint screenshot | XCUITest `screenshot` |

Expectations (`expect:`), all polled until true or the timeout:

| Step | Default timeout | iOS |
|------|-----------------|-----|
| `state <s> [or <s2>…]` — `unconfigured idle queued engaged_chat engaged_audio engaged_video secure_messaging ended engaged_unknown` | 30 s | marker `harness_engagement_state` |
| `auth authenticated\|unauthenticated` | 15 s | marker `harness_auth_state` |
| `error <code>` (`<prefix>*` matches a prefix) / `no error` | 15 s | marker `harness_last_error` |
| `message from visitor\|operator "<text>"` | 30 s | a cell `chat_message_<role>_<n>` whose value is the text |
| `screen main\|chat\|call\|survey\|secure_messaging\|secure_message_sent\|secure_transcript\|settings\|bubble` — `main` is strict: the app's main screen is there and no SDK screen covers it. `secure_messaging` is the welcome screen, `secure_message_sent` the confirmation after sending, `secure_transcript` the transcript (the chat screen; pair it with `expect: state secure_messaging`) | 15 s | `screen_main`, `chat_root_view`, `call_root_view`, `survey_submit_button`, `secureConversations_welcome_textView`, `secureConversations_confirmationCheckMessages_button`, `chat_root_view`, `screen_settings_barButtonItem_done`, `bubble_view` |
| `text on screen "<text>"` — the text is readable on the screen right now. Read from a screenshot with text recognition, so it does not touch the app: use it when the question is what the visitor sees without scrolling (an `expect: message` lookup walks the chat rows and can move the list). Compares letters and digits only | 15 s | XCUITest `expectTextOnScreen` (screenshot + Vision text recognition) |
| `survey` | 15 s | = `screen survey` |
| `visitor video on\|off` — the visitor's own video, read from the call's video button | 15 s | `media_video_button` label non-empty = on |
| `visitor video stays on` — watched for the whole `within` window; fails the moment it reads off | 15 s | same button, polled until the window ends |
| `visitor preview visible` — the visitor's own video tile shows the camera picture. Needs the harness fake camera: the tile exists even when empty, so the picture is recognised by the fake camera's colours | 15 s | screenshot of the element labelled "Your Video"; at least half of it is the fake camera's blue |
| `visitor preview stays visible` — watched for the whole `within` window; fails the moment the picture is gone, and if it never changes (frozen) | 15 s | same screenshot, polled until the window ends; the yellow bar must be seen in 2 different places |
| `call connected` — the call screen shows a running duration ("00:07"), not the connecting counter | 15 s | `call_duration_label` in clock format |
| `alert <name>` — `any engagement_ended queue_closed queue_full leave_queue end_engagement leave_conversation expired_access_token unexpected_error media_source_not_available` | 15 s | `alert_root`, `alert_close_engagementEnded`, … (APP-HOOKS.md section 3) |

Operator (`operator:`), passed to `operator/operator` (see operator/README.md); `within Ns` → `--timeout N`:
`check`, `accept [chat|audio|video]` (→ `--media`), `send "<text>"`, `expect-message "<text>"`, `end`,
`expect-engagement-ended`, `set-available`, `set-unavailable`, `reconnect` (reload the hub tab during an
engagement and wait for the engagement view to return), `expect-visitor-audio` (during an audio or video
call: plays a 1 kHz tone on the Mac's speakers, which the simulator hears through the Mac's microphone,
and asserts that this pitch arrives in the visitor's audio stream in the operator's browser; needs
speakers, not headphones; unmutes the Mac for two seconds and restores the mute; test-only form
`expect-visitor-audio silent` plays silence and must fail).

Mock (`mock:`, only with `--offline`; drives the mock hub in `operator/test/` as visitor/backend):
`incoming chat|audio|video`, `visitor says "<text>"`, `visitor ends`, `operator available|unavailable`.

## Product behaviour a scenario must follow

Learned live; a scenario that ignores these fails at its own step, not because of the SDK.

- **Authenticated chat queues on the first message.** For an authenticated visitor `start chat`
  opens the chat transcript and does not queue. The visitor is queued only after sending a
  message, and the "Before We Continue" confirmation appears after that message too. Order:
  `start chat`, `expect: screen chat`, `send "…"`, `tap alert positive if shown`,
  `expect: state queued`, then `operator: accept`. Example: `chat-authenticated.scenario`.
- **A survey replaces the "engagement ended" alert.** When the operator ends an engagement and
  the site has a survey, the survey opens straight away with no alert. Example:
  `chat-operator-ends-survey.scenario`.

## How the runner executes a scenario (iOS tools named as the example)

1. Preconditions (environment problems exit 3, the scenario did not run): `env-check`
   (`--need jwt` when needed), `operator check` must be `ready` (if the scenario has operator
   steps), the platform's visitor runner built (iOS: `build-for-testing` when sources changed), harness device ready and
   GliaTestApp running (`--prepare` runs `device-prepare` first).
2. Per attempt: optional video; a preamble (step 0) that clears the session, sends a ping
   deeplink, dismisses the one-time SpringBoard "Open in …?" dialog, closes leftovers and waits for
   `unconfigured`/`idle`; then the steps; then cleanup (operator `end` if an accept is still open,
   deeplinks `engagement/end` + `session/clear`) so the next attempt starts idle.
3. Consecutive `expect:` and UI `visitor:` steps run as ONE call of the platform driver's
   `run-visitor-steps` (iOS: one `xcodebuild test-without-building`, `Segments/testRunSteps`). Deeplinks
   run between them through the driver's `open-url`; operator steps call the operator CLI.
4. Checkpoints: every expectation, every XCUITest visitor step and every passing operator step
   gets a screenshot `screenshots/<nn>-<side>-<step>.png` (visitor: simulator screen written by the
   test; operator: the hub tab). Deeplink and mock steps have none: the following expectation is
   their checkpoint. A failing visitor step saves `…-FAILED.png`; a failing operator step points to
   the operator CLI's DOM + screenshot in `operator/` and adds `…-FAILED-visitor.png`.

## Run directory

```
runs/<TICKET>/scenario/<name>/
  summary.md                 verdict PASS | FAIL | FLAKY | INFRA FAILURE | NOT RUN, failing step, pointers
  preconditions.log
  attempt-<n>/
    result.md                table: # | side | step | result | duration | screenshot
    screenshots/             <nn>-<side>-<step>.png
    logs/runner.log          every command (JWT redacted), operator output, batch timings
    logs/batch-NN.json       per-step visitor results; batch-NN-steps.json (what was asked), batch-NN-driver.log
    logs/app.log             the app's console output, redacted, with a marker line per harness action
    operator/                operator failure artifacts (DOM + PNG; may contain PII, keep local)
    video.mp4                only with --video-on-failure, only when the attempt failed
```
A new run of the same scenario and ticket replaces that scenario's directory.

## Exit codes (`scripts/scenario-run`)

| Code | Meaning |
|------|---------|
| 0 | passed |
| 1 | scenario failed: an assertion on the visitor or operator side |
| 2 | usage error or invalid scenario file |
| 3 | environment not ready, scenario not run: env file/variable, operator not ready (Chrome, login, availability, selectors at `check`), simulator/app not prepared, JWT script failed |
| 4 | infrastructure: xcodebuild/test runner, simulator, `simctl`, CDP, operator selector failure mid-scenario, app not idle at the preamble |
| 5 | FLAKY: failed, then passed on the `--retry` attempt (never reported as a clean pass) |

`--retry` retries after 1 or 4 only, once.

## Offline self-test (regression of the harness itself)

```
scripts/scenario-run selftest-offline <worktree> --offline --prepare [--app <GliaTestApp.app>] [--run <T>]
```
`--offline` needs no env file, site, queue or operator Chrome: `device-prepare` gets a temporary env
file with a FAKE site (configure fails, state stays `unconfigured`), the operator side runs against
`operator/test/mock-server.mjs` in a throwaway headless Chrome on free ports (never 9222), started
and killed by the runner. Needs `npm ci` in `operator/` and Google Chrome (`CHROME_BIN` overrides).

Failure paths, deterministic (`--offline` only): `GLIA_HARNESS_SELFTEST_FAIL=<step>[:<attempt>,…]`
replaces the expected value of that expectation (visitor `expect:` or `operator: expect-message`)
on the given attempts (default 1), so a real XCUITest/operator assertion fails:
- `GLIA_HARNESS_SELFTEST_FAIL=11 … --offline` → exit 1, `summary.md` names step 11.
- `GLIA_HARNESS_SELFTEST_FAIL=11:1 … --offline --retry` → attempt 1 fails, attempt 2 passes → exit 5 FLAKY.
- `GLIA_HARNESS_SELFTEST_FAIL=19:1,2 … --offline --retry` → operator assertion fails twice → exit 1.

## Files

| File | Status |
|------|--------|
| `selftest-offline` | verified offline (fake site + mock hub) |
| `chat-queued` | phase 3 "start chat -> queued"; visitor only; live run pending (owner's site/queue) |
| `chat-basic` | phase 5; mechanics proven offline, live run pending (owner's site/queue + operator) |
| `video-connected`, `video-operator-reconnect` | verified live on beta 2026-12-10 |
| `audio-connected`, `secure-messaging-basic`, `chat-authenticated`, `chat-operator-ends-survey`, `chat-visitor-ends` | phase 7 DRAFTS, UNVERIFIED |

Current status and live history of every file: `scripts/scenario-status`.

## Draft and verified

A new scenario is a draft (`status: unverified`). It earns `status: verified` when all three hold:

1. its last three live runs are passes, one after another (`scenarios/history.tsv`, written by `scenario-run`);
2. it was shown to fail when the behaviour it checks is broken;
3. the owner has looked at its screenshots once.

`scripts/scenario-status promote <name> --shown-failing "<evidence>" --owner-reviewed` checks the first
and records the other two in the file's header; only the owner promotes. The label matters to the
loop: a failing draft exits 6 ("the scenario may be wrong") and never counts against the code under
test, while a failing verified scenario exits 1 and does.
