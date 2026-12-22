---
name: test-app
description: Build, install, launch and test the Glia Widgets test app on Android (an emulator, a real device or apksim) or iOS (a simulator or a real device), with the Glia Hub as the operator side. It detects the platform from the repo it runs in. Use this skill whenever the user wants to run, install or try the test app, check a Widgets or Core SDK change on a device, test chat, secure conversations, audio or video calls, authentication or the deep link, or test against beta, acceptance, a devspace, prod EU or prod US, even if they do not say "test app".
---

# Test the Widgets test app

The test app is how we see the SDK working for real. Follow the steps in order. Start with the platform and the environment check below. Then ask everything you need before the build: Glia environment, config, Core SDK, the target when step 6 says to ask, Hub login, the GVA queue and any transfer target (step 10), the site's push setup for a push test (step 12), and when you drive the Hub, which browser (step 7) and the Hub tab warning. Then the run itself needs no answers.

## Pick the platform

Run `.claude/skills/test-app/scripts/platform`. It prints `android` or `ios` from the repo you run in. Then read `references/<platform>.md` in this skill before step 1, and keep to it. This file holds what is the same on both platforms: the order, the questions, the rules and the report. Each numbered step here has a matching step in the platform file, with the app, the commands and the element ids. When the two seem to differ, the platform file wins for how, and this file wins for what and why.

## Run each scenario in a subagent

Ask every question in the main conversation, before the build. Then hand each scenario to the `test-app-runner` agent (`.claude/agents/test-app-runner.md`), with the platform, the answers, the target and what to check. It runs on Sonnet and preloads this skill. If that agent is not available, use a general-purpose subagent and tell it to read this skill and the platform file. A device run takes many tool calls and screen reads, and a subagent keeps them out of the main conversation.

- Build once, before you start any runner. Runners only install and test.
- Runners may run in parallel when they use different targets and do not need the same Hub operator. Otherwise run them one after another.
- The runner follows this skill and asks nothing. It reports in the format of step 13, with no IDs, Hub URL, tokens or chat text.
- Live logs (step 8) stay in the main conversation, because the user acts during the run.

## Check the environment first

Before any other step, run `.claude/skills/test-app/scripts/check-env.sh` and show the user its table. It runs the check for the platform and says in a few words what each tool does. It also counts devices. Its config rows show which config keys are set and where (step 2), and which Core SDK the build uses (step 3). It prints only ok, missing, set, empty, unset and counts, never paths, device ids or config values, because the output lands in chat. To print one section, pass `tools`, `devices` or `config`. Only no argument and `tools` set the exit code.

- If required rows are missing, list all of them at once, with the fix each row's note gives.
- Never install anything yourself. Installs need sudo, Homebrew or an installer, so the user runs them. Run a command for them only after they approve that exact command.
- Checkpoint: after each tool install, run `check-env.sh tools` and show the new table. Go to step 1 only when it exits 0.
- The platform file says what to do about each optional row.

## 1. Pick the environment

Ask which environment to use only when the user has not named one. Default to beta when they do not care. Beta is for Glia staff test sites. An outside contributor uses the region of their own site. So when `GLIA_REGION` is unset and the site may not be a Glia test site, ask which region it is on.

- **beta**: `GLIA_REGION=beta`, or leave it unset.
- **prod EU** and **prod US**: `GLIA_REGION=eu` or `GLIA_REGION=us`.
- **Internal environments** (acceptance, devspaces), Glia staff only: `GLIA_REGION` is the environment's custom domain. Skip them for anyone else.

How the app turns the value into a region is in the platform file.

- Glia staff only: internal environments need the company VPN. Ask the user to turn it on before anything else. Without it every request fails, and the failure looks like an SDK bug. Beta needs no VPN.
- For prod EU and prod US, get the user's explicit confirmation before you start any engagement. Prod data is real, and operators or reports may see it.

## 2. Check the config

Both platforms use the same keys. Where they live and how the app gets them is in the platform file.

- Always needed: `GLIA_SITE_ID`, `GLIA_QUEUE_ID`.
- `GLIA_REGION`: needed for every environment except beta.
- `GLIA_JWT`: only when the scenario authenticates (step 4).
- `GLIA_HUB_URL` is read by this skill, not by the app. It is the Hub the operator uses for the chosen environment. You need it only when you drive the Hub as operator (step 7).
- Read the config rows from `check-env.sh`. Each row shows whether a key is `set`, `empty` or `unset`, and its source.
- If a key is missing, or the user says the values belong to another environment, ask the user to add or change them. Do not guess a site ID, queue ID or URL. Checkpoint: after a key is added or changed, run `check-env.sh config` and check its row.
- **Saved settings beat the config.** On both platforms the app saves what it last used. After an environment change, clear the app's saved state as the platform file says, or the app still talks to the old environment.

## 3. Pick the Core SDK

Core changes are tested in this app too, so know which Core the build uses: the released Core the repo pins, or a local Core checkout. The "Core SDK" row of `check-env.sh` shows which one is configured. The platform file says how to switch. The Core SDK source is available only to Glia engineers. Without a Core checkout, use the released Core, and say that Core traces and forcing the engagement path (step 9) are not possible.

- Decide from the context, without asking. The task names a Core change, a Core branch or the Core repo, or you are working in the Core repo: use local Core. The task is about a released version: use released. Nothing points either way: keep whatever is configured and say which one it is.
- Ask only when the context conflicts with the configuration and the choice changes the result.
- The user says "my change", but the Widgets branch has no code changes: ask whether the change is in Widgets or Core. This is the one case where asking is right. Both repos branch from `development`, unless the user names another base. Compare against the fetched base, because the local `master` is often stale and lists unrelated files. Changes only in `*.md` files do not count, because they do not change what runs. Run `git fetch origin development`, then `git diff --stat $(git merge-base HEAD origin/development) -- <app and SDK paths> ':!*.md' | tail -1` and `git status --short -- <app and SDK paths> ':!*.md'`. The platform file names the paths and the Core checkout. For Core, run the same in the Core checkout with only `':!*.md'` as the path filter.
- With local Core, the build takes whatever the checkout holds, uncommitted changes included. Record its branch and commit: `git -C <core checkout> rev-parse --abbrev-ref HEAD` and `git -C <core checkout> rev-parse --short HEAD`.

## 4. Authentication (only when a step needs it)

Check for a JWT only when the scenario authenticates. Secure Conversations always needs authentication.

1. Check the `GLIA_JWT` config row from `check-env.sh`.
2. If it is missing, ask the user to add it where the platform file says. Do not ask for a pasted token.
3. Get the token into the app as the platform file says. Never read the screen while the token field is visible, because the screen read prints every text field.

Never print the token or decode its claims into your output, and never write it into repo files, logs, shared screenshots or reports. It is a credential.

The app's settings screen shows the site ID, queue ID and region. Do not read it with a screen read, and do not share screenshots of it.

For Secure Conversations, the queue must have secure messaging turned on. Otherwise the app says messaging is unavailable, which looks like an SDK bug. How to send a message, open the conversation and attach a harmless file is in the platform file.

## 5. Build, install and launch

All in the platform file. "The app starts" means the SDK initializes and the Authenticate button can be used. An error message or a crash is a failure.

## 6. Pick where to run

The platform file has the targets, what each is good for, and the order to pick them in. Two rules hold on both platforms:

- A call where the operator must hear the visitor needs a real device. If none is connected, ask the user to connect one.
- A connected device or a running simulator or emulator wins, because it is already running and the user most likely wants it. When several are available, ask which one, by name. Keep device ids out of the report.

## 7. Operator side: the Glia Hub

Any scenario with an operator (chat replies, calls, ending from the operator side) needs the Hub at `GLIA_HUB_URL` (step 2). Read the value from the config and open it. The browser tool needs the literal URL, so it lands in your own tool calls. That is fine, but never put it in your reply or report.

**The user can be the operator.** When the user drives the test (live logs, step 8) or says they will answer as operator, they accept the engagement in their own Hub tab. Then you need no `GLIA_HUB_URL` and open no Hub tab. This holds for calls too: a call test then needs no Claude in Chrome.

**When you drive the Hub, pick the browser by the scenario.** Ask before the build, because a change of browser can need a restart.

- No audio or video (chat, GVA transfer, Live Observation, Call Visualizer without video): in the Claude desktop app, use its built-in browser. The CLI has no built-in browser, so it uses Claude in Chrome.
- Audio or video: use Claude in Chrome. The built-in browser cannot grant camera and microphone permissions. In the desktop app, the user turns Claude in Chrome on under Connectors in the + menu of the message box. Turning it on in a running session can need a restart of the desktop app. If it stays off, say so and offer a chat-only test.
- Before a call, ask the user to allow camera and microphone for the Hub site in Chrome. The extension may not be able to click that prompt, because it belongs to the browser, not to the page.

1. Ask the user to log in to the Hub by hand and leave it open. Never type Hub credentials yourself.
2. Built-in browser: use it with that login.
3. Claude in Chrome: you can only use tabs that you open. A new Hub tab shares the user's login, but it takes over their operator session, and their own tab stops getting engagements. Tell the user this before you open it.
4. In the Hub, set the operator to available. The availability buttons are Video, Audio and Chat. Chat is enough for a chat or Secure Conversations test. The operator may already be available when the Hub loads. The red button sets the operator unavailable and opens a menu of reasons. Pick any neutral one.
5. Accept the incoming engagement when the visitor queues. The incoming card shows only a visitor number or name and the queue, not the device. So before you accept, check that exactly one engagement appeared right after the app queued. After you accept, check that the Device field in the visitor panel matches the test device. If it does not, end the engagement at once. On prod, use a queue that real visitors do not reach. If another visitor queues, do not accept it. Set the operator back to unavailable and stop.
6. A secure message reaches the operator only while the operator is available for chat. It arrives as an incoming chat engagement, not as a follow-up. Accept it in the Live view.
7. When the run ends, close the Hub tab you opened, so the user's own tab gets engagements again. Tell them to reload it.

## 8. Observe: temporary traces and live logs

Decide from the goal whether you need this, without asking. Use it when the answer depends on something the screen cannot show, such as timings, counts or background behavior. For example: "does Core leave a socket open after the app goes to background?" For a plain flow check such as "does the chat work", add no traces.

Every temporary trace line contains the text `TEMP_TRACE`, so one filter shows Widgets and Core lines together in time order. Write them with the plain system logger the platform file names, not with the SDK loggers. The SDK loggers change the line and pass it to their other logging adapters, and a temporary trace should stay on the device. The repo rules against plain logging cover committed code, and these lines are never committed. The platform file says how to read them.

- Traces in Core need local Core (step 3). The released Core cannot take traces. Say so and offer to switch.
- Core traces go into the code under test. Ask only when the request does not make the case clear.
  - The user tests their own Core change: add the traces in their checkout. A worktree holds only committed code and would miss the change.
  - The user checks existing behavior, and the checkout holds unrelated work (another branch or uncommitted changes): add a Core worktree next to it. By default, base it on the tag of the Core version the repo pins, because that is the Core the app ships with. Base it on `origin/development` after a fetch only when the question is about upcoming Core behavior. Core `development` can be ahead of the pin and may not compile against the Widgets branch. The platform file says how to link the worktree and undo it.
- No personal data in a trace. Log object ids or hash codes, states, counts and times only. No chat text, names, tokens, hostnames or URLs.
- Traces stay in the working tree or a worktree. Never commit them. Before any commit, `git grep -n TEMP_TRACE` must find nothing, in both repos. At the end, remove them, or list each file and line that still has one.

Live logs while the user tests on a real device: stream the trace lines to a file in `$TMPDIR` in the background, filtered to `TEMP_TRACE` or to what the question needs. Never stream Core's socket logging, because a debug Core logs whole socket frames, chat text included. The user drives the app. This is the one case where the user acts during the run. When they say they are done, stop the stream and report counts and timings, for example: sockets opened 3, closed 3, last close 1.2 s after background. Keep raw lines out of the report unless they are needed and contain no personal data.

## 9. Live Observation and the engagement path

Live Observation lets the operator watch the visitor's app in the Hub. During an ongoing engagement, Core sends the app's own windows to the operator. It runs only during an engagement, so start a chat first.

- The site must have Live Observation turned on. With the observation indication setting also on, the app tells the visitor when it starts.
- Pause and resume: the test app has controls that call the SDK's Live Observation pause and resume. Where they are is in the platform file. Check in the Hub that the operator's view stops and comes back.
- Core also pauses it while the app is in the background. The integrator's pause wins over coming back to the foreground.

Core runs an engagement on the interactions path or the legacy path. A Core feature flag picks it: interactions only when two server flags are both on. The app has no setting for it, and released Core follows the server. To force a path, hardcode the flag in a Core worktree linked as local Core, print `TEMP_TRACE connectors forced=<value>` from it, and confirm the path on the device before you trust the result. The platform file has the flag, the files and the commands.

Name the path in the report's first line. At the end, remove the worktree with `git worktree remove --force`, because it holds the uncommitted hardcode, then undo the local Core link, then check that `git grep -n TEMP_TRACE` finds nothing in both repos. The installed app keeps the forced path until the next build. So after removing the worktree, rebuild and reinstall without the hardcode, or uninstall the app.

## 10. GVA and transfers

A GVA (Glia Virtual Assistant) is a bot that answers the chat. The SDK picks how to draw each GVA reply from the message metadata.

- The app must start the chat on the GVA's queue. Before the build, ask whether `GLIA_QUEUE_ID` is the GVA queue. If it is not, ask the user to put the GVA queue ID into `GLIA_QUEUE_ID`. Never guess an ID. A new value needs the app's saved state cleared (step 2).
- If the user mentions a transfer, ask at once, with the other questions before the build, for the target: the queue name or the operator name. The operator who takes over must be available on that queue. A transfer to a live operator brings in the Hub and its questions (step 7).
- Without a transfer, a GVA test needs no Hub and no Claude in Chrome.

| Reply type | Looks like | Check |
|---|---|---|
| `plainText` | An operator bubble | The text shows. |
| `quickReplies` | A bubble, plus chips above the input | Chips show only while it is the last message. A tap hides them. |
| `persistentButtons` | A bubble with a message and buttons | The buttons stay in the chat after a tap. |
| `galleryCards` | Cards, each with an image, a title, a subtitle and buttons | The row scrolls horizontally and snaps to a card. |

Buttons and chips have no fixed id, so tap them by text. The platform file has the ids of the other parts. The button decides what a tap does, not the reply type. Without a URL, the tap sends the button text as the visitor's reply. Check that it shows as a visitor message and the GVA answers. An `http` or `https` URL opens outside the app, so bring the app back as the platform file says. `tel:` opens the dialer and `mailto:` the email app. A broadcast event only shows a message that the action is not supported on mobile.

After a transfer, the chat shows "Transferring", then the operator's "has joined the conversation" message. Check that the GVA messages above stay in the chat and that the operator's messages arrive.

## 11. Call Visualizer

Call Visualizer lets an operator join a visitor from a visitor code, for example while they talk on the phone. No setting in the app, the SDK config or this skill turns it on, so do not ask whether it is enabled.

- The engagement starts without a queue and without a chat. Do not start a chat first, because a chat is a different engagement.
- After the SDK starts, show the visitor code, in a dialog or in a view on the main screen. The platform file says how.
- The code is short-lived and refreshes itself. Read it right before the operator enters it in the Hub: it is the single-digit texts in the code view, in order. Never put it in the report.
- When the operator sends the request, the code closes. A dialog then asks to let the operator view the app screen. Tap "Allow". The site can turn this dialog off. A request nobody answers ends with a message that the request timed out.
- The engagement then starts, and the operator watches the app screen (Live Observation, step 9).
- The operator can offer video. Accept the dialog and the call screen opens. The app asks for the camera only for two-way video, and for the microphone only for two-way audio. Video from a Hub you drive needs Claude in Chrome (step 7).
- To end it, end it from the app or let the operator end it in the Hub. It ends quietly, with no survey and no end dialog.

## 12. Push notifications (optional)

A push test checks that a Glia push reaches the device, shows a notification, and opens the right screen on a tap. Run it only when the user asks for it. Before the build, check what the platform file lists: the push keys, a target that can receive pushes, and the notification permission. The site must have push set up for this app. This skill cannot check that, so ask the user to confirm it.

No notification shows while the app is in the foreground. That is by design. So send the app to the background before the push. Do not force-quit it. Have the operator send a fixed, harmless text such as `push check 1`. A live chat notification shows that text. So you can tap the notification by a known text, without reading the rest of the screen.

| Push | Trigger | A tap opens |
|---|---|---|
| Live chat message | During a chat, background the app. The operator sends the text in the Hub. | The ongoing chat |
| Secure Conversations message | Authenticate (step 4) and send one message, so a conversation exists. Background the app. The operator accepts it in the Hub (step 7) and replies. | The conversation, when the visitor is authenticated and is the one the push is for |

- On a real device, do not read the screen or take a screenshot while the notification list is open. It shows the user's other notifications.
- Put no notification text in the report, because it carries chat content.
- When no notification arrives within a minute, check in the order the platform file gives. When all of it holds, the cause is the site's push setup. Ask the user to check the site. Do not report it as an SDK bug.

## 13. How to behave during a device test

A device test should finish without the user watching it. Act like a careful real user:

- Accept every consent and permission dialog. They are part of the normal flow. Examples: "Before We Continue" for Live Observation, and the system notification permission right after it.
- Retry a failed step up to three times, like a person would. Log each failed try with its error. The server can return short runs of 5xx errors.
- Stop only on a real blocker: a crash, a login form you have no credentials for, or the VPN being down. Then report what you saw.
- Never wait idle for an answer in the middle of a run. Everything you need was asked before the build. Live logs (step 8) are the only exception.

Start the report with one line: platform, environment, build, device by model (and `simulator` or `emulator` when it is one), Core (`released <version>` or `local <branch>@<commit>`), and the engagement path when the test forced or checked one (step 9). Then list each scenario with its result. A scenario the target cannot cover gets "not covered on <target>", never "passed". Add screenshots or log excerpts for failures. Leave out device ids, site IDs, queue IDs, the Hub URL, visitor codes, notification text, tokens and token claims. List any `TEMP_TRACE` lines still in place, with file and line.

After a prod run, tell the user which prod keys are still in the config, by name only, and ask whether to restore the previous values. Do not restore them yourself, because the user may want to keep them.
