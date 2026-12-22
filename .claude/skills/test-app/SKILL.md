---
name: test-app
description: Build, install, launch and test the Widgets test app (GliaTestApp) on an iOS simulator or a connected iPhone, with the Glia Hub as the operator side. Use this skill whenever the user wants to run, install or try the test app, check a Widgets or Core SDK change on a simulator or an iPhone, test chat, secure conversations, audio or video calls, authentication, GVA, Call Visualizer or push, or test against beta, acceptance, a devspace, prod EU or prod US, even if they do not say "test app".
---

# Test the Widgets test app

The test app, GliaTestApp (`GliaTestApp/`, scheme `GliaTestApp`), is how we see the SDK working for real. Never use the legacy `TestingApp` scheme. Follow the steps in order. Start with the environment check below. Then ask everything you need before the build: Glia environment, config, Core SDK, the target when step 6 says to ask, Hub login, the GVA queue and any transfer target (step 10), the site's push setup for a push test (step 12), and when you drive the Hub, which browser (step 7) and the Hub tab warning. Then the run itself needs no answers.

Drive the simulator with AXe (`axe`). Every command needs `--udid`. Read the screen with `axe describe-ui --udid $UDID | python3 -I .claude/skills/test-app/scripts/ui.py -`. It lists each element's type, accessibility id, label, value and centre. `ui.py - TEXT` prints only the centre of the element with that id, label or value, and `ui.py - --has TEXT` prints only `yes` or `no`. `ui.py` reads the plain `describe-ui` JSON. `describe-ui --agent` prints other JSON, with rows under `data.capture.rows` and the fields `id|action|type|label|value`. There `id` is an AXe ref such as `e36`, not the accessibility id, and the label stands in its place when there is one. `ui.py` finds nothing in that output.

Act by accessibility id: `axe tap --id main_chat_button --udid $UDID`. Add `--wait-timeout 10` when the element may still be appearing. `--id` matches the exact id only, and it fails in three cases:

1. The id repeats ("Multiple (2) ... matched"). Add `--element-type Button`, or tap by label and type: `axe tap --label Allow --element-type Button`.
2. "Nothing accessible is at the matched element's tap point", as with `bubble_view`. Get the centre with `ui.py - bubble_view` and tap it with `axe tap -x <x> -y <y>`.
3. A system prompt or dialog covers the app. Answer it first. The failed tap may still have sent input.

`describe-ui` can lag a new screen or dialog by a few seconds and still list the screen underneath. Examples are the chat, the Secure Conversations welcome screen, "Before We Continue" and the notification prompt. A tap by id then fails as in case 2. So after a tap that opens something, poll `ui.py - --has <id>` every second for up to 10 s before you decide. Or take a screenshot, but never on Settings or while a field holds a token.

Type with `printf %s 'push check 1' | axe type --stdin --udid $UDID`. AXe types through the simulator's hardware keyboard layout. A wrong layout changes symbols, for example `-` became `+` and `_` became `?`. Keep chat text to letters, digits and spaces, or pass the `--layout` that `authenticate.sh` printed (step 4). In the chat, the first typed letter shows as a capital (`hello` becomes `Hello`). That is not a bug. Take a screenshot with `axe screenshot --udid $UDID --output "$TMPDIR/screen.png"`. Without AXe, use mobile-mcp (`.mcp.json`). `mobile_list_elements_on_screen` lists each element with a ref such as `@e12`, its label and its accessibility id (`id=`). Tap by ref with `mobile_click_on_screen_at_coordinates`. Many ids show twice, once as `Other` and once as `Button`: tap the `Button`. Refs hold only until the screen changes, so list again after every tap that opens something. Group known steps in `mobile_batch_commands` with `listElementsAtEnd`, and wait with its `delay` step. Type into the focused field with `mobile_type_keys`. It needs more calls than AXe, because it can neither tap by id nor wait for one.

`describe-ui` in every mode, and every screenshot, shows text field values and chat text in plain text. Chat bubbles even carry their text as their id (`ChatTextContentView`). So never read the screen while a field holds a token (step 4) or on the Settings screen (step 2), and never put chat text in the report. `ui.py` refuses to list the tree in both places. mobile-mcp has no such guard: `mobile_list_elements_on_screen` shows field values and chat text too (`value=`), and so does `mobile_take_screenshot`. So without AXe, never list the screen or take a screenshot while the token alert or Settings is open, and skip the steps that read Settings (step 10).

## Run each scenario in a subagent

Ask every question in the main conversation, before the build. Then hand each scenario to the `test-app-runner` agent (`.claude/agents/test-app-runner.md`), with the answers, the target and what to check. It runs on Sonnet and preloads this skill. If that agent is not available, use a general-purpose subagent and tell it to read this skill. A device run takes many tool calls and screen reads, and a subagent keeps them out of the main conversation.

- Build once, before you start any runner. Runners only install and test.
- Runners may run in parallel when they use different targets and do not need the same Hub operator. Otherwise run them one after another.
- The runner follows this skill and asks nothing. It reports in the format of step 13, with no IDs, Hub URL, tokens or chat text.
- Live logs (step 8) stay in the main conversation, because the user acts during the run.

## Check the environment first

Before any other step and before the first question, run `.claude/skills/test-app/scripts/check-env.sh` and show the user its table. A missing tool or key changes what you need to ask. It checks Xcode 26 or later and that `xcode-select` points into it, Swift 6.2 or later, an iOS simulator runtime, `python3`, AXe, mobile-mcp and `git-lfs`, and says in a few words what each one does. It also counts booted simulators, iPhone simulators and connected iPhones. Its config rows show which config keys are set and where (step 2), and which Core SDK the build uses (step 3). It prints only ok, missing, set, empty, unset and counts, never paths, UDIDs, device names or config values, because the output lands in chat. To print one section, pass `tools`, `devices` or `config`. Only no argument, `tools` and `config` set the exit code. A `moved` row means a `local.env` from an earlier version of this skill, which is no longer read. Ask the user to move its keys to `local.properties`. A `bundled` row means the Xcode project copies `local.properties` into an app. Stop and ask the user to remove the reference in Xcode (Delete, then Remove Reference), because a build would carry the secrets.

- If required rows are missing, list all of them at once. Guide each fix with `README.md`, "Requirements". Link the README and do not copy its steps. After the user fixes them, run `check-env.sh` again with no argument and show the new table. Go to step 1 only when it exits 0. Do the same after any later fix, a tool install or a config key.
- Never install anything yourself. Installs need sudo, Homebrew or the App Store, so the user runs them. Run a command for them only after they approve that exact command.
- If AXe is missing, tell the user it is optional but helps. It acts by id and label, and types from standard input, so a token never lands in a tool call. Without it, you read the screen with mobile-mcp and tap by ref, which costs more calls, and no script stops a screen read that would show a token or the Settings values. Ask once whether they want to install it: `brew install cameroncooke/axe/axe`, then `brew pin axe`. It is pinned on purpose. It comes from a third-party tap with one maintainer and is GPL-3.0, so upgrade it only after reading the release.
- If the AXe row says "not pinned", tell the user and suggest `brew pin axe`.
- Without AXe, authentication cannot keep the token out of your tool calls. Ask the user to authenticate by hand in the simulator, or skip the scenario.

## 1. Pick the environment

Ask which environment to use only when the user has not named one. Default to beta when they do not care. Beta is for Glia staff test sites. An outside contributor uses the region of their own site. So when `GLIA_REGION` is unset and the site may not be a Glia test site, ask which region it is on.

- **beta**: `GLIA_REGION=beta`, or leave it unset. `scripts/launch.sh` then passes `env=beta`.
- **prod EU** and **prod US**: `GLIA_REGION=eu` or `GLIA_REGION=us`. The app turns these into the predefined environments.
- **Internal environments** (acceptance, devspaces), Glia staff only: `GLIA_REGION` is the environment's custom domain. Skip them for anyone else.

Every other value becomes `Environment.custom(URL)` (`GliaTestApp/Extensions/ConfigurationExtensions.swift`). `launch.sh` adds `https://` to a bare domain, because Core takes only the scheme and host of a custom URL (`GliaCore.Region.custom`).

- Glia staff only: internal environments need the company VPN. Ask the user to turn it on before anything else. Without it every request fails, and the failure looks like an SDK bug. Beta needs no VPN.
- For prod EU and prod US, get the user's explicit confirmation before you start any engagement. Prod data is real, and operators or reports may see it.
- When the environment differs from the one the app last ran with, uninstall the app before the install in step 5: `xcrun simctl uninstall $UDID com.glia.GliaTestApp`. Then grant the permissions again (step 5). Saved settings from the old environment would otherwise mix with the new config.

## 2. Check the config

All config lives in `local.properties` at the repo root (gitignored) or in environment variables. Use only these. The file is read as Java properties, the same as on Android: one `KEY=value` per line, no quotes, `#` starts a comment line. So the Android Widgets repo's `local.properties` works here too, because a site and a queue do not depend on the platform. It keeps setup the same for everyone, avoids hidden state, and keeps environment details out of this public repo.

The app has no build-time config. It keeps its settings in UserDefaults. `scripts/launch.sh` reads the keys and launches the app with `CONFIGURATION_URL` set to a `gliatestapp://configure` link (`ConfigurationDeeplinkHandler`). The app applies it every time it becomes active (`GliaTestApp.handleProcessEnvironment`), also after a system alert closes. So every launch through `launch.sh` starts from the config, and a changed value needs only a new launch, not a rebuild. It also means a value changed in Settings is lost the next time the app becomes active. `launch.sh --saved` launches without the link, so the saved settings stay (step 10). The values never appear in a tool call or in the output. Never print the full link yourself. Without AXe, still launch with `launch.sh`. Do not use mobile-mcp's `mobile_launch_app` with its `environment` argument, because that puts the values in the tool call.

A key in `local.properties` wins. `launch.sh` reads the environment variable only when the key is missing from `local.properties`. So `GLIA_SITE_ID=... launch.sh ...` changes nothing when `local.properties` has `GLIA_SITE_ID`.

- Always needed: `GLIA_SITE_ID`, `GLIA_QUEUE_ID`. Without a queue ID, the app uses the site's default queues, so the test can reach another queue than you think.
- `GLIA_REGION`: needed for every environment except beta.
- `GLIA_JWT`: needed for authentication (step 4).
- `GLIA_HUB_URL` is read by this skill, not by the app. It is the Hub the operator uses for the chosen environment. You need it only when you drive the Hub as operator (step 7).
- Read the config rows from `check-env.sh`. Each row shows whether a key is `set`, `empty` or `unset`, and its source, `local.properties` or `env`. `empty` means the key is in `local.properties` with no value. It still wins, so the app gets the empty value.
- If a key is missing, or the user says the values belong to another environment, ask the user to add or change them. Do not guess a site ID, queue ID or URL. Checkpoint: after a key is added or changed, run `check-env.sh` again and show its row.

To start from a clean app, uninstall it: `xcrun simctl uninstall $UDID com.glia.GliaTestApp`. It drops the saved settings and the permissions. Do this after a change of environment, then install again. A launch without config shows the alert "Configuration Failed" when the SDK configures.

The Settings screen (`main_settings_button`, `GliaTestApp/Views/Settings/SettingsView.swift`) and its queue picker show the site ID, queue IDs and environment. There, read the screen only with `ui.py - TEXT` and `ui.py - --has TEXT`. Never list the tree, walk it with your own script, grep it or take a screenshot of it. A grep prints the matching line, ID included. Do not type config into it either. `launch.sh` covers that. The one exception is picking a queue by name (step 10).

## 3. Pick the Core SDK

Core changes are tested in this app too, so know which Core the build uses. By default Widgets builds against the released GliaCoreSDK xcframework. Its version is in the `ios-bundle` release URL in `WidgetsDependencies/Package.swift`. `scripts/local-core enable [path]` builds it from a local ios-sdk checkout instead (`../ios-sdk` by default), and `scripts/local-core disable` goes back. The script writes an untracked manifest, so no tracked file changes. The "Core SDK" row of `check-env.sh` shows which one is configured, and whether the local checkout exists. `scripts/local-core status` prints the checkout's path, so show only its `[on]` or `[off]`. The Core SDK source is available only to Glia engineers. Without a Core checkout, use the released Core, and say that Core traces and forcing the engagement path (step 9) are not possible. Core has no test app of its own, so Core changes are checked here.

- Decide from the context, without asking, and do not list it among your questions. The task names a Core change, a Core branch or the Core repo, or you are working in the Core repo: use local Core. The task is about a released version: use released. Nothing points either way: keep whatever is configured and say which one it is.
- Ask only when the context conflicts with the configuration and the choice changes the result.
- The user says "my change", but the Widgets branch has no code changes: ask whether the change is in Widgets or Core. This is the one case where asking is right. Both repos branch from `development`, unless the user names another base. Compare against the fetched base, because the local `master` is often stale and lists unrelated files. Changes only in `*.md` files do not count, because they do not change what runs. Run `git fetch origin development`, then `git diff --stat $(git merge-base HEAD origin/development) -- GliaWidgets GliaTestApp WidgetsDependencies ':!*.md' | tail -1` and `git status --short -- GliaWidgets GliaTestApp WidgetsDependencies ':!*.md'`. For Core, run the same in `../ios-sdk` with only `':!*.md'` as the path filter.
- After every switch, resolve packages again and build into a new derived data folder. SwiftPM otherwise keeps the old Core: `xcodebuild -resolvePackageDependencies -workspace GliaWidgets.xcworkspace -scheme GliaTestApp`.
- Check that the build really used the checkout: `grep -c 'SwiftCompile.*/GliaCoreSDK/GliaCoreSDK/' "$TMPDIR/app-build.log"` must be above 0. A released build compiles no Core sources, so it prints 0.
- With local Core, the build takes whatever the checkout holds, uncommitted changes included. Record its branch and commit: `git -C ../ios-sdk rev-parse --abbrev-ref HEAD` and `git -C ../ios-sdk rev-parse --short HEAD`.

## 4. Authentication (only when a step needs it)

Check for a JWT only when the scenario authenticates. Secure Conversations always needs authentication. Without it, `main_secure_messaging_button` shows "Engagement Failed".

1. Check the `GLIA_JWT` config row from `check-env.sh`.
2. If it is missing or empty, ask the user to add it to `local.properties` or the environment. Do not ask for a pasted token.
3. Configure first (step 5). Wait until `ui.py - --has Verified` says `yes`, then close any alert or screen, so the main screen shows `Authenticate`. Run too early, and the script says "the JWT alert did not open".
4. Run `.claude/skills/test-app/scripts/authenticate.sh $UDID`. It takes about 20 s.

The script fills the JWT alert ("Add JWT authentication token", `ContentView.swift`) and types the token from `local.properties` or the environment through standard input. It prints status lines only, never the token, a field value or the screen:

- `layout: <name>`: the keyboard layout that typed a harmless probe exactly. The script tries the probe in the empty Access Token field first, because a wrong layout changes symbols in the token. When you already know the layout, pass `--layout <name>` to skip the probe.
- `authenticated` or `already authenticated`: the toggle now reads `Deauthenticate`.
- `failed: ...`: the reason. The script cancels the alert when it can.

After "failed: the app shows Authentication Failed", the alert gives no useful reason. Dismiss it with `axe tap --label OK --element-type Button`. Then report that the JWT may not belong to the site in `GLIA_SITE_ID`, or may have expired, and ask the user to check it. After "no keyboard layout typed the probe exactly", report it with the layouts tried.

- Never generate, fetch or ask for a token. Use only `GLIA_JWT`. A token you make yourself proves nothing about the user's setup, and it puts a credential in your output.
- Never type the token yourself. `authenticate.sh` is the only way it reaches the app.
- Never list the tree or take a screenshot while a token alert is open. `ui.py` refuses to list it. Never work around that with a plain `describe-ui`, `--agent` or a screenshot.
- Never print the token or decode its claims into your output, and never write it into repo files, logs, shared screenshots or reports. It is a credential.

The "Refresh Token" alert (`main_refresh_access_token_button`) has the same fields, and `authenticate.sh` does not fill it. Report a refresh test as not covered.

For Secure Conversations, the queue must have secure messaging turned on. Otherwise the app says "Message Center Unavailable", which looks like an SDK bug. "Secure" (`main_secure_messaging_button`) always opens the welcome screen (`EngagementLauncher.startSecureMessaging`). Type into `secureConversations_welcome_textView` and tap `secureConversations_welcomeSend_button`. To open the conversation, tap `secureConversations_welcomeCheckMessages_button` on the welcome screen, or `secureConversations_confirmationCheckMessages_button` on the confirmation screen after a send. The send reaches the Hub as one incoming chat engagement (step 7), and the conversation opens about 3 s after the operator accepts. When the operator ends it, no survey shows. Close the chat with `header_close_button`.

For an attachment test, first put harmless files in the simulator's Photos. The app's own icon works where the site allows images: `xcrun simctl addmedia $UDID GliaTestApp/Assets.xcassets/AppIcon.appiconset/512x512_light.png`. Some sites allow videos only. For them, record 2 s of the home screen with the simulator's own tools, not ffmpeg. Press home first, so the video shows no chat. SIGINT stops the recording and writes the file.

```
axe button home --udid $UDID; sleep 2
xcrun simctl io $UDID recordVideo --codec=h264 "$TMPDIR/test-video.mov" >/dev/null 2>&1 & rec=$!
sleep 3; kill -INT $rec; wait $rec
xcrun simctl addmedia $UDID "$TMPDIR/test-video.mov"
```

Go back with `axe tap --label "Glia Test" --udid $UDID` on the home screen. A new `launch.sh` would start a new console log.

Open the menu with `secureConversations_welcomeFilePicker_button` on the welcome screen, or with the label `Pick attachment` in the conversation. It offers only what the site allows (`AttachmentOptions` in GliaWidgets), such as Photo Library, Take Photo or Video and Browse. Tap `Photo Library` at its point from a screenshot. The library runs outside the app, so AXe does not see it. Take a screenshot with `xcrun simctl io $UDID screenshot "$TMPDIR/picker.png"` and tap by point. The library may hold videos from earlier runs. Pick the newest one, the last thumbnail. A video then opens the "Choose Video" screen, which AXe does not see either. Tap `Choose` by point from a new screenshot. The file is ready when `secureConversations_file_attachment_ready_to_send` shows. The tree can take up to 30 s to show it, so poll that long. Then send with `secureConversations_welcomeSend_button` or `chat_sendButton`. A sent video shows the label `Delivered` and the id `chat_message_video_visitor_downloaded`. If no allowed file type works, report the attachment as not covered.

## 5. Build, install and launch

Pick the target first (step 6), because the build is for one simulator, by its UDID. The simulator slice of GliaCoreSDK is arm64 only, so `generic/platform=iOS Simulator` fails. The project uses Swift Package Manager only, so there is no `pod install`.

```
xcodebuild -workspace GliaWidgets.xcworkspace -scheme GliaTestApp -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$TMPDIR/gliatestapp-dd" \
  build > "$TMPDIR/app-build.log" 2>&1; echo $?
grep -E 'error:|BUILD FAILED' "$TMPDIR/app-build.log"
xcrun simctl install $UDID "$TMPDIR/gliatestapp-dd/Build/Products/Debug-iphonesimulator/GliaTestApp.app"
.claude/skills/test-app/scripts/launch.sh $UDID "$TMPDIR/app-console.log"   # in the background
```

Capture the build's exit code as shown, because piping into `tail` hides a failure. Read only the error lines on a failure. A cold build takes about a minute. `launch.sh` runs until the app exits, so start it in the background. A new launch ends the old one, because it terminates the running app. At the end of a run, stop the `launch.sh` you started: stop its background task, or run `xcrun simctl terminate $UDID com.glia.GliaTestApp`, which ends `launch.sh` too. Use a new `-derivedDataPath` after a Core switch (step 3). Read JSON with `python3 -I`. This skill needs no `jq` and no `xcbeautify`.

Grant camera, microphone and photos before the first launch, and again after every uninstall: `xcrun simctl privacy $UDID grant camera com.glia.GliaTestApp`, and the same with `microphone` and `photos`. Notifications cannot be granted this way.

On the main screen (`GliaTestApp/Views/ContentView/ContentView.swift`), the SDK starts when you tap `main_configure_sdk_button`. It shows `main_configure_sdk_button_loading` while it works. Its label changes from `Play` to `Verified`, and the console log shows "SDK has been configured". It takes about 5 to 10 s, so poll `ui.py - --has Verified` every second for up to 20 s rather than check once. Auto-configure is on by default, so starting a chat, a call or authentication configures first. "The app starts" means configure succeeds. The alert "Configuration Failed" or a crash is a failure, with one exception. Right after a fresh install, the first configure can fail with "Configuration Failed" (GliaError 3). Its `OK` has no id, so tap it with `--label OK --element-type Button`. Then launch again with `launch.sh` and configure again. Only a second failure counts.

A chat runs like this:

1. Tap `main_chat_button`. The chat opens (`chat_root_view`).
2. Before any message, "Before We Continue" asks for consent, and then iOS asks "Would Like to Send You Notifications". Neither `Allow` has a stable id, so tap each with `axe tap --label Allow --element-type Button`. The notification prompt does not show when the permission is already granted. Until both are answered, `--id` taps fail (case 3 at the top of this skill). Both can lag in `describe-ui`, so look for them as the top of this skill says.
3. The input `chat_textView` is covered by `chat_textEntryPlaceholderLabel`. Tap the placeholder by id and type with `axe type --stdin`. A `chat_sendButton` tap by id can leave the text in the field, so tap its centre from `ui.py - chat_sendButton`. The visitor joins the queue only after this first message. A keyboard tip may show. Tap `Continue`.
4. While queued, the header has `header_close_button`. It opens `alert_confirmation_leaveQueue`. Leave with `alert_positive_button`.

`header_end_button` shows only after an operator joined. To end the chat from the app, tap it and confirm `alert_confirmation_endEngagement` with `alert_positive_button` ("Yes"). The site may then show a survey. Dismiss it with `survey_cancel_button`, or send it with `survey_submit_button`. When the operator ends it, the same survey shows. Without a survey, the alert `alert_close_engagementEnded` shows, and its button has the same id. `header_back_button` shrinks the chat to a bubble (`bubble_view`). Tap the bubble's centre from `ui.py - bubble_view` to come back, because a tap by id finds nothing there.

An audio call (`main_audio_button`) runs like this:

1. A consent dialog may show first, with a title such as "Terms and Conditions". Tap `--label Allow --element-type Button`. A call shows no notification prompt.
2. The call screen (`call_root_view`) waits for the operator. `call_duration_label` shows "We are here to help!" until then, not a counter. The header has `header_close_button`. Mute, Speaker and Chat are disabled, so they have no ids yet.
3. The call connects about 3 to 6 s after the operator accepts. Then `call_duration_label` shows `00:01` and up, and the header has `header_end_button` and `header_back_button`. The buttons are `media_mute_button` (it becomes `media_unmute_button`), `media_speaker_button` and `media_minimize_button`. The chat button's id holds the unread count, such as `media_chat, 1 unread message_button`, so tap the centre from `ui.py - Chat`. On a simulator the speaker button stays selected, so there is nothing to check there.
4. To end it, tap `header_end_button`, then `alert_positive_button` in `alert_confirmation_endEngagement`. The survey follows (`survey_cancel_button`). The Hub shows "The visitor has hung up".

The actions menu (`main_actions_menu`) holds `main_visitorInfo_button`, `main_sensitiveData_button` and `main_resume_button`. "End Engagement" and "Clear Session" have no id, so tap them by label. `main_entry_widget_embedded_button` appears twice, so tap it by point.

## 6. Pick where to run

| Target | Good for | Not for |
|---|---|---|
| Simulator | UI, chat, secure conversations, GVA, Call Visualizer without video, push (step 12), most flows | Calls where the operator must see or hear the visitor, because the simulator has no camera |
| iPhone | Calls with audio and video, final checks | Quick checks, because it is slower to set up. Glia staff only, see below |

Pick the target in this order. Ask only where a step says so:

1. Run `check-env.sh devices`, and run it again after the user plugs in an iPhone.
2. A call where the operator must see or hear the visitor needs an iPhone. If none is connected, ask the user to connect one.
3. An iPhone is connected: use it. List it with `xcrun devicectl list devices` and name it by its model in the report. When several are connected, ask which one, by name.
4. A simulator is booted: use it. List with `xcrun simctl list devices booted`. When several are booted, ask which one, by name, for example "iPhone 17 Pro, iOS 26.2".
5. None: boot one. List with `xcrun simctl list devices available`. In the newest iOS section, pick "iPhone <N> Pro" with the highest N, and name it to the user. Names such as Pro Max and Air make a plain sort pick the wrong one. Do not ask. Xcode creates about a dozen simulators itself, so the choice says nothing about the user. Ask only when the user named a device that matches more than one. Boot it with `xcrun simctl bootstatus $UDID -b`. It boots, then waits until the simulator is ready. To let the user watch, open the viewer. Xcode 27 has no Simulator app, so run `open -a "$(xcode-select -p)/../Applications/DeviceHub.app"`. On older Xcode, run `open -a Simulator`. At the end, shut down a simulator you booted: `xcrun simctl shutdown $UDID`.

Keep UDIDs and device IDs out of the report. A connected iPhone wins, because the user most likely plugged it in to use it.

An iPhone needs more, and this skill has not yet run on one. Mark iPhone results as such in the report.

- A device build needs the team's "Widgets - GliaTestApp" provisioning profile, which only Glia staff have. Build with `-destination "platform=iOS,id=<device id>"`. The app is then in `Debug-iphoneos`.
- Install with `xcrun devicectl device install app --device <device id> <path to GliaTestApp.app>`. Launch with `launch.sh --device <device id> <log>`, which uses `xcrun devicectl device process launch --console`. Read `--help` of each first.
- AXe drives an iPhone that is paired, in Developer Mode and unlocked. Check it with `axe doctor --udid <device id>`.

Simulator pitfalls:

- The simulator shares the Mac's network. There is no switch for one simulator. A network switch means turning the Mac's Wi-Fi off and on, which also cuts the user's own connection and their Hub tab. Ask before you do it, or use an iPhone where the user switches by hand.
- The simulator has no camera. Video from the visitor needs an iPhone.

## 7. Operator side: the Glia Hub

Any scenario with an operator (chat replies, calls, ending from the operator side) needs the Hub at `GLIA_HUB_URL` (step 2). Print only that key, from the repo root: `. .claude/skills/test-app/scripts/config.sh; value GLIA_HUB_URL`. Never read `local.properties` with a file read or `cat`, because that prints every value. Open the URL. If `GLIA_HUB_URL` is missing, ask the user to add it, then run `check-env.sh` again (step 2). The browser tool needs the literal URL, so it lands in your own tool calls. That is fine, but never put it in your reply or report.

**The user can be the operator.** When the user drives the test (live logs, step 8) or says they will answer as operator, they accept the engagement in their own Hub tab. Then you need no `GLIA_HUB_URL` and open no Hub tab. This holds for calls too: a call test then needs no Claude in Chrome.

**When you drive the Hub, pick the browser by the scenario.** Ask before the build, because a change of browser can need a restart.

- No audio or video (chat, GVA transfer, Live Observation, Call Visualizer without video): in the Claude desktop app, use its built-in browser. The CLI has no built-in browser, so it uses Claude in Chrome.
- Audio or video: use Claude in Chrome. The built-in browser cannot grant camera and microphone permissions. In the desktop app, the user turns Claude in Chrome on under Connectors in the + menu of the message box. Turning it on in a running session can need a restart of the desktop app. If it stays off, say so and offer a chat-only test.
- Before a call, ask the user to allow camera and microphone for the Hub site in Chrome. The extension may not be able to click that prompt, because it belongs to the browser, not to the page.

1. Ask the user to log in to the Hub by hand and leave it open. Never type Hub credentials yourself.
2. Built-in browser: use it with that login.
3. Claude in Chrome: you can only use tabs that you open. A new Hub tab shares the user's login, but it takes over their operator session, and their own tab stops getting engagements. Tell the user this before you open it.
4. In the Hub, set the operator to available. The availability bar has Video, Audio and Chat icons, then a circle-slash button that sets the operator unavailable. Chat is enough for a chat or Secure Conversations test. The Hub shows a logo splash for about 5 s after it opens, so wait before you look. The operator may already be available when the Hub loads. The bar shifts while the page loads, so take a screenshot before you click. The circle-slash button opens a list of reasons: Debugging, Meal Break, Quick Break, Restroom, Training and With Customer. Pick Debugging.
5. Accept the incoming engagement when the visitor queues. Its card is red while it rings. The card shows only a visitor number or name and the queue, not the device. So before you accept, check that exactly one engagement appeared right after the app queued. Accept takes about 2 s, so wait before you click again. Then the visitor panel opens. Its Device field is sometimes empty, so do not rely on it. When it shows a model and OS that do not match the test device, end the engagement at once. On prod, use a queue that real visitors do not reach. If another visitor queues, do not accept it. Set the operator back to unavailable and stop.
6. A secure message reaches the operator only while the operator is available for chat. It arrives as an incoming chat engagement, not as a follow-up. Accept it in the Live view.
7. A site can send automatic messages when the operator accepts, such as a menu or a system message. They are not operator replies.
8. After an engagement ends, the Hub shows "Waiting for visitors".
9. When the run ends, set the operator unavailable if you made it available. Wait until the red timer shows, because a tab closed before that leaves the operator available. Then close the Hub tab you opened, so the user's own tab gets engagements again. Tell them to reload it.

## 8. Observe: temporary traces and live logs

Decide from the goal whether you need this, without asking. Use it when the answer depends on something the screen cannot show, such as timings, counts or background behavior. For example: "does Core leave a socket open after the app goes to background?" For a plain flow check such as "does the chat work", add no traces.

The app and Core write their logs to standard output (`debugPrint`, `print`, `NSLog`). `log stream` does not show them. Only the console of `simctl launch --console-pty` does, and `launch.sh` writes it to the log file you give it. Write temporary traces with plain `print("TEMP_TRACE ...")`. Every trace line contains the text `TEMP_TRACE`. Do not use the SDK loggers, for three reasons:

1. One filter then shows Widgets and Core lines together in time order, whatever the SDK's log level is.
2. The SDK loggers also pass lines to Glia's remote logging and telemetry. A temporary trace should stay on this machine.
3. The repo rule against `print()` covers committed code, and these lines are never committed.

Read them with `grep TEMP_TRACE "$TMPDIR/app-console.log"`, while the app runs or after.

- `launch.sh` drops these lines before they reach the file, because they can carry personal data. It also masks the config values in the rest. Never read the raw console another way.
  - Lines from `WebChatConnector.SocketManager`. It logs whole chat payloads.
  - The `DeeplinksService` line "URL is not valid". It prints a link with the site ID.
  - Any line with `Token=`.
- So the log is short. A chat or call run usually leaves 10 to 15 lines, and the file can stay unchanged for minutes during a call. That is not a broken log. The filter passes each line on at once.
- After every run, check the log with `.claude/skills/test-app/scripts/check-log.sh "$TMPDIR/app-console.log"`. It counts each config value and each dropped text in the log and prints only names and counts. Any count above 0 makes it exit 1. Then report the names with a count above 0, and do not share the log.
- OpenTelemetry span JSON also shows in the console. `SIMCTL_CHILD_ENABLE_STDOUT_LOG_EXPORTER=true` in front of `launch.sh` makes it much more verbose. Leave it off unless the question is about telemetry.
- Traces in Core need local Core (step 3). The released xcframework cannot take traces. Say so and offer to switch.
- Core traces go into the code under test. Ask only when the request does not make the case clear.
  - The user tests their own Core change: add the traces in their checkout. A worktree holds only committed code and would miss the change.
  - The user checks existing behavior, and the checkout holds unrelated work (another branch or uncommitted changes): add a Core worktree next to it, for example `git -C ../ios-sdk worktree add ../ios-sdk-trace <tag>`. By default, base it on the tag of the released pin (the version in `WidgetsDependencies/Package.swift`), because that is the Core the app ships with. Base it on `origin/development` after a fetch only when the question is about upcoming Core behavior. Core `development` can be ahead of the pin and may not compile against the Widgets branch.
  - Link a worktree with `scripts/local-core enable ../ios-sdk-trace`, then resolve packages and use a new derived data folder (step 3). The first build from a fresh worktree compiles all of Core. At the end, run `scripts/local-core disable`, resolve again and remove the worktree.
- No personal data in a trace. Log object ids, states, counts and times only. No chat text, names, tokens, hostnames or URLs.
- Traces stay in the working tree or a worktree. Never commit them. Before any commit, `git grep -n TEMP_TRACE` must find nothing, in both repos. At the end, remove them, or list each file and line that still has one.

Live logs while the user tests: start `launch.sh` in the background with a fresh log file. The user drives the simulator or the iPhone. This is the one case where the user acts during the run. When they say they are done, stop it and report counts and timings, for example: sockets opened 3, closed 3, last close 1.2 s after background. Keep raw lines out of the report unless they are needed and contain no personal data.

For background behavior, iOS suspends an app a few seconds after it leaves the foreground, unless it holds a background mode, such as audio during a call. This skill has no checked way to log when iOS suspends or resumes the app. Say so in the report instead of guessing. Send the app to the background with `axe button home --udid $UDID`.

## 9. Live Observation and the engagement path

Live Observation lets the operator watch the visitor's app in the Hub. During an ongoing engagement, Core sends the app's own windows to the operator. It runs only during an engagement, so start a chat first.

- The site must have Live Observation turned on. With the observation indication setting also on, the app shows the visitor the snackbar "Your app screen is visible to the operator." when it starts (`ChatViewModel+LiveObservation.swift`, `showSnackBarIfNeeded`).
- Pause and resume: the test app has no pause button. Its "Show Sensitive Data" screen calls `Glia.sharedInstance.liveObservation.pause()` when it opens and `resume()` when it closes (`GliaTestApp/Views/SensitiveData/SensitiveDataView.swift`). The chat covers the main screen, so first shrink it with `header_back_button`. Open `main_actions_menu`, then tap `main_sensitiveData_button`. Check in the Hub that the operator's view stops. The Hub then says "Live observation is paused to protect the visitor's sensitive information." Close with `sensitiveData_close` and check that the view comes back, about 3 s later. Return to the chat with the centre of `bubble_view` (step 5).

Core runs an engagement on the interactions path or the legacy path. `FeatureFlagManager.isConnectorsEnabled` picks it (`GliaCoreSDK/GliaCoreSDK/Utilities/FeatureFlag/FeatureFlagManager.swift` in ios-sdk): interactions only when the two server flags `iosEnableWebConnectors` and `backendEnableWebConnectors` are both on. The app has no setting for it, and released Core follows the server.

To force a path, hardcode it in Core:

1. Add a Core worktree on the pin's tag and link it as local Core (step 8). Do not edit the user's own checkout when it holds other work. Before the run, check the build log: `grep -c 'SwiftCompile.*ios-sdk-trace/GliaCoreSDK/' "$TMPDIR/app-build.log"` must be above 0. Otherwise the build did not use the worktree. Resolving packages takes about 10 s, and the first build from the worktree about 30 s more than a released build.
2. Make `isConnectorsEnabled` run `print("TEMP_TRACE connectors forced=false")` and return `false` for legacy, or `true` for interactions. Every Core caller reads this property, Secure Conversations included.
3. Confirm the path in the app. Do not assume the hardcode took effect: `grep -c 'TEMP_TRACE connectors forced' "$TMPDIR/app-console.log"` must be above 0 after the visitor queues. Core reads the flag often, so expect many lines.

On released Core, there is no single line that names the path. On the interactions path, Core logs "Interaction created via service-request" when the visitor queues (`Enqueuer.swift`). Its absence alone proves nothing, because the log level may hide it.

Name the path in the report's first line. At the end, run `scripts/local-core disable`, remove the worktree with `git worktree remove --force`, because it holds the uncommitted hardcode, then check that `git grep -n TEMP_TRACE` finds nothing in both repos. The installed app keeps the forced path until the next build. So after removing the worktree, reinstall the earlier released build if its derived data folder still exists. Otherwise rebuild without the hardcode, or uninstall the app.

## 10. GVA and transfers

A GVA (Glia Virtual Assistant) is a bot that answers the chat. The SDK picks how to draw each GVA reply from the message metadata (`GvaCardType` in `GliaWidgets/Sources/ViewModel/Chat/Data/Gva.swift`, mapped to chat items in `ChatItem.swift`).

- The app must start the chat on the GVA's queue. Before the build, ask whether `GLIA_QUEUE_ID` is the GVA queue. If it is not, ask for the GVA queue: its ID in `GLIA_QUEUE_ID`, or its name. Never guess an ID or a name. A new `GLIA_QUEUE_ID` needs only a new launch through `launch.sh` (step 2).
- With a queue name, pick the queue in Settings (`GliaTestApp/Views/Settings/`). Settings and its picker show the site and queue IDs. So use only the commands below: no tree listing, no tree walk of your own, no screenshot.
  1. Launch with a plain `launch.sh`, tap `main_configure_sdk_button` and wait for `Verified` (step 5). The picker loads the queues through the SDK, so without it the picker shows "Failed to load queues".
  2. Tap `main_settings_button` and poll `ui.py - --has screen_settings_barButtonItem_done`.
  3. The picker button (label `List`) shows only while "Use Default Queue" is off. `launch.sh` turns the switch off when `GLIA_QUEUE_ID` is set. So check `ui.py - --has List` first. If it says `no`, tap `axe tap --label 'Use Default Queue' --element-type CheckBox`, wait 2 s and check again. Tap once more if it still says `no`.
  4. Tap `axe tap --label List`. Wait about 3 s for the rows. `ui.py - --has 'Failed to load queues'` must say `no`.
  5. Tap the row with `axe tap --label '<name>'`. The picker closes by itself. Do not tap the picker's `Done`. It has the same label as the Settings `Done` and saves nothing.
  6. Tap `screen_settings_barButtonItem_done`. Settings saves only on Done.
  7. Launch again with `launch.sh --saved` and a new log file, then configure. Run `check-log.sh` on each log file. The app takes the queue when the SDK configures, and a second configure in the same launch failed in one run. A plain `launch.sh` would put the `local.properties` queue back.
  8. Confirm the pick. Open Settings, then `List`, and wait about 3 s. The picked row has a checkmark (id `checkmark`, label `Selected`). `ui.py - '<name>'` and `ui.py - checkmark` must print `y` values less than 30 apart. Tapping the row again closes the picker. Then close Settings with `Cancel`.
- The GVA should answer soon after the first message. No answer within about 1 min means a wrong queue or a GVA that is down. Report the test as blocked, not as an SDK failure.
- To restore the `local.properties` queue, launch with a plain `launch.sh`. The console log masks only the configured values, so the picked queue's ID can show there. Keep console lines out of the report.
- If the user mentions a transfer, ask at once, with the other questions before the build, for the target: the queue name or the operator name. The operator who takes over must be available on that queue. A transfer to a live operator brings in the Hub and its questions (step 7).
- Without a transfer, a GVA test needs no Hub and no Claude in Chrome.

| Reply type | View | Check |
|---|---|---|
| `plainText` | An operator bubble (`GvaResponseTextView`) | The text shows. |
| `quickReplies` | A bubble, plus buttons above the input (`QuickReplyView`) | A tap hides them. |
| `persistentButtons` | A bubble with buttons (`GvaPersistentButtonView`) | The buttons stay in the chat after a tap. |
| `galleryCards` | A row of cards (`ChatView.GvaGallery.swift`), each with an image, a title, a subtitle and buttons. AXe does not show the image. | The row scrolls horizontally. |

Quick reply chips and bubble buttons have no id. Their accessibility label is their text, so tap them by label. Persistent buttons sit inside the bubble's group. To scroll a gallery, run `axe swipe` from right to left at the row's `y`, taken from `ui.py`. The button decides what a tap does, not the reply type (`ChatViewModel.gvaOptionAction` in `ChatViewModel+GVA.swift`). Without a URL, the tap sends the button text as the visitor's reply. Skip chips that ask for a human, such as "Talk to a human", unless the test plans a transfer. Check that it shows as a visitor message and the GVA answers. An `http` or `https` URL opens Safari. In a simulator the page may stay blank, so check that Safari is in front before you call it a failure. If the app stays in front, report the URL button as not confirmed. Come back with `xcrun simctl launch $UDID com.glia.GliaTestApp`, and check that the chat is still there. `tel:` and `mailto:` open the phone or Mail app, which a simulator may not have. A broadcast event only shows the alert "This action is not currently supported on mobile".

To end a GVA chat, tap `header_end_button`, then `alert_positive_button`. No survey shows.

After a transfer, the chat shows "Transferring", then the operator's "has joined the conversation" message. Check that the GVA messages above stay in the chat and that the operator's messages arrive.

## 11. Call Visualizer

Call Visualizer lets an operator join a visitor from a visitor code, for example while they talk on the phone. No setting in the app, the SDK config or this skill turns it on, so do not ask whether it is enabled.

- The engagement starts without a queue and without a chat. Do not start a chat first, because a chat is a different engagement.
- Configure first (`main_configure_sdk_button`, step 5). Then tap `main_visitor_code_alert_button` for the code in a sheet, or `main_visitor_code_embedded_view_button` for the code in a view on the main screen. That id is on a Button and a Group, so add `--element-type Button`. Tap it again to close the view.
- The code is short-lived and refreshes itself. Read it right before the operator enters it in the Hub: it is the labels of `visitor_code_number_slot_at_index_0` to `visitor_code_number_slot_at_index_4`, in order (`VisitorCodeView.swift`). Never put it in the report.
- In the Hub, set the operator available for Chat first (step 7), so the Hub is in its normal state. Then open the apps grid button at the top left. It opens on the "Live Observation and CoBrowsing" panel. Type the code into "External ID or Visitor Code" and click Start.
- When the operator sends the request, the code view closes. If the site asks for consent, "Before We Continue" asks to let the operator view the app screen. Poll for it with `ui.py - --has GliaWidgets.AlertView`, because `describe-ui` shows it as a Group by that name. Tap `--label Allow --element-type Button` (`CallVisualizer.Coordinator.handleEngagementRequestOutcomeNil`). A request nobody answers ends with the snackbar "The engagement request has timed out."
- The engagement then starts, and the Hub shows the app screen about 4 to 6 s after Start. The AXe tree shows no `bubble_view` here. So check the engagement in the Hub's view of the app screen and in the console with `grep -c startEngagement "$TMPDIR/app-console.log"`.
- The operator can offer video with "Start Video" in the Hub's top bar, one-way or two-way. Accept the alert and the call screen opens, or decline with `alert_negative_button`. A simulator has no camera, so two-way video needs an iPhone. Video from a Hub you drive needs Claude in Chrome (step 7).
- To end it, tap "End Engagement" by label in `main_actions_menu`, or let the operator end it in the Hub. The app shows nothing when it ends. The Hub shows the dialog "Engagement Ended" over the app view (`CallVisualizer.Coordinator.end`). Take a screenshot and click its OK.

## 12. Push notifications (optional)

A push test checks that a Glia push reaches the device, shows a notification, and opens the right screen on a tap. Run it only when the user asks for it. The app uses APNs only, with no Firebase and no keys. The Debug build registers for the APNs sandbox (`AppState.applyPushNotificationConfig`). Check these before the build:

1. The site must have push set up for the bundle ID `com.glia.GliaTestApp` on the APNs sandbox. This skill cannot check that, so ask the user to confirm it.
2. A target: an iPhone, or a simulator on an Apple-silicon Mac, which gets a real sandbox APNs token. A real Glia push reaches a simulator, for a live chat and for Secure Conversations.
3. The notification permission. iOS asks for it when a chat opens (step 5). Tap `--label Allow --element-type Button`. It cannot be granted ahead with `simctl privacy`.

No banner shows while the app is in the foreground. So open the chat or the conversation first, then send the app to the background with `axe button home --udid $UDID` before the push. Do not terminate it. Have the operator send a fixed, harmless text such as `push check 1`.

| Push | Trigger | A tap opens |
|---|---|---|
| Live chat message | During a chat, background the app. The operator sends the text in the Hub. | The ongoing chat. The test app's push handler resumes it (`GliaTestApp.handleSecureMessagePush`) |
| Secure Conversations message | Authenticate (step 4) and send one message, so a conversation exists. Background the app. The operator accepts it in the Hub (step 7) and replies. | The conversation, when the visitor is authenticated and is the one the push is for. Only a reply in an accepted engagement was tested. Report a push for a closed conversation as not covered. |

Check that the banner is there without reading its text: `axe describe-ui --udid $UDID | python3 -I .claude/skills/test-app/scripts/ui.py - --has NotificationShortLookView`. It prints `yes` or `no`. Then tap it with `axe tap --id NotificationShortLookView --udid $UDID`. The banner shows within a few seconds of the operator's reply, so poll for up to a minute. The chat or the conversation must open (`chat_root_view`). If the tap fails, report the notification as shown and the tap as not checked.

- To check only that the app shows notifications, without Glia, send a local push: write `{"aps":{"alert":{"title":"Test","body":"push check 1"}}}` to `$TMPDIR/payload.apns` and run `xcrun simctl push $UDID com.glia.GliaTestApp "$TMPDIR/payload.apns"`. This proves nothing about the site's push setup.
- On an iPhone, do not read the screen or take a screenshot while the notification list is open. It shows the user's other notifications.
- Put no notification text in the report, because it carries chat content.

When no notification arrives within a minute, check in this order:

1. The app was in the foreground.
2. APNs: the console log shows "Registered for remote notifications." or "Failed to register for remote notifications." (`AppDelegate.swift`). The second line means the target got no APNs token.
3. The permission was denied at the prompt. Uninstall, install and allow it at the next chat.
4. None of the above: the site's push setup for the bundle ID. Ask the user to check the site. Do not report it as an SDK bug.

## 13. How to behave during a device test

A device test should finish without the user watching it. Act like a careful real user:

- Accept every consent and permission dialog. They are part of the normal flow. Examples: "Before We Continue" for Live Observation, and the iOS notification prompt right after it. Tap each with `--label Allow --element-type Button`.
- Retry a failed step up to three times, like a person would. Log each failed try with its error. The server can return short runs of 5xx errors.
- Stop only on a real blocker: a crash, a login form you have no credentials for, or the VPN being down. Then report what you saw.
- Never wait idle for an answer in the middle of a run. Everything you need was asked before the build. Live logs (step 8) are the only exception.

Start the report with one line: environment, build (Debug), target by model and iOS version, with "simulator" for a simulator, Core (`released <version>` or `local <branch>@<commit>`), and the engagement path when the test forced or checked one (step 9). Then list each scenario with its result. Add screenshots or log excerpts for failures, never one that shows a token, a config value or chat text. Leave out UDIDs, device IDs, site IDs, queue IDs, the Hub URL, visitor codes, notification text, tokens, token claims and local paths. Add the result of `check-log.sh` (step 8). List any `TEMP_TRACE` lines still in place, with file and line.

After a prod run, tell the user which prod keys are still in `local.properties`, by name only, and ask whether to restore the previous values. Do not restore them yourself, because the user may want to keep them.
