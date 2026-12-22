# iOS

The iOS part of the test-app skill. `SKILL.md` has the shared order, rules and report. The steps below have the same numbers.

The test app is **GliaTestApp** (scheme `GliaTestApp`, bundle ID `com.glia.GliaTestApp`, folder `GliaTestApp/`), a SwiftUI app. Do not use the legacy `TestingApp` unless the user asks for it. Paths below are from the root of the iOS Widgets repo. The Core checkout is `../ios-sdk` unless `scripts/local-core status` names another one.

Drive the simulator with mobile-mcp. Pass the device id from `mobile_list_available_devices` to every call.

- Read the screen with `mobile_list_elements_on_screen`. Each line has a ref such as `@e12`, the type, `label=`, `id=` (the SwiftUI or UIKit accessibility identifier) and the position.
- Tap by ref: `mobile_click_on_screen_at_coordinates` with `ref: "@e12"`. A ref holds only until the screen changes, so list again after every navigation.
- Pick the element by `id=` when it has one, otherwise by `label=`. Some buttons show twice, as `Other` and as `Button` with the same id. Tap the `Button`.
- Chain known steps (tap, wait, tap) in `mobile_batch_commands`, with `listElementsAtEnd: true` when you need the next screen.
- Shell work (build, install, launch, logs) uses `xcodebuild` and `xcrun simctl`.

Ids that exist on `development` and that this skill uses are listed in the steps below. For anything else, read the screen and pick by id or label. Do not take ids from the glia-mobile-loop harness docs: some of them are only on its unmerged branch.

## Check the environment first

`check-env.sh` here checks Xcode (26 or later), an iOS simulator runtime and mobile-mcp. It counts booted simulators, iPhone simulators and paired iPhones or iPads, and prints no names or UDIDs. Each missing row says how to fix it. mobile-mcp is set up through `/setup`, iOS Simulator (`.claude/skills/setup/references/ios-sim-setup.md`).

## 1. Pick the environment

The app takes the environment as `env`: `beta`, `us`, `eu`, or a URL for an internal environment. Any value that is not one of the three names becomes `Environment.custom(URL)` (`GliaTestApp/Extensions/ConfigurationExtensions.swift`). So for a custom domain, set `GLIA_REGION` to the full base URL the environment uses, for example `https://<domain>`, not the bare domain. Ask the user for it, do not guess.

## 2. Check the config

All config lives in `local.properties` in the repo root (gitignored) or in environment variables, the same as on Android. GliaTestApp reads no config at build time. The skill reads the keys and hands them to the app at launch, in the `CONFIGURATION_URL` launch variable:

```
gliatestapp://configure?site_id=<GLIA_SITE_ID>&env=<GLIA_REGION or beta>&queue_id=<GLIA_QUEUE_ID>
```

The app parses it each time it comes to the foreground and saves it (`GliaTestApp.handleProcessEnvironment`, `ConfigurationDeeplinkHandler`).

- A key in `local.properties` wins, even with an empty value. The environment variable counts only when the key is missing from the file. The config row's source is `local.properties` or `env`.
- Ask the user to add a missing key to `local.properties`, one `KEY=value` line each. It needs no session restart. The same file from the Android Widgets repo works here, because a site and a queue do not depend on the platform. Never ask them to put values in `.claude/settings.local.json`: it is tracked in this repo.
- Never read `local.properties` with a file read or `cat`, because that prints the values. To get the values into a command, source `.claude/skills/test-app/scripts/load-config.sh` at its start. It exports the keys and prints nothing. Shell state does not last between commands, so source it in every command that uses a value.
- Build the URL in the shell from the variables (step 5), so the values never show up in your tool calls or output. Do not pass it through `mobile_launch_app`'s `environment` argument, because that puts the values in the tool call.
- `GLIA_HUB_URL` is the one value you need as text (SKILL.md, step 7). Print it with `. .claude/skills/test-app/scripts/load-config.sh; printf '%s\n' "$GLIA_HUB_URL"`.
- A changed value needs no rebuild, only a relaunch with the new URL.

**Saved settings beat the config.** The app keeps the configuration, queue, features and auth behaviour in UserDefaults, and Core keeps the visitor session. After an environment change, uninstall the app before you install it again (`xcrun simctl uninstall <udid> com.glia.GliaTestApp`). If the old visitor still shows (an old chat history), tap the More menu (`main_actions_menu`), then "Clear Session".

The app's Settings screen (`main_settings_button`) shows the site ID. Do not open it to check the config, and do not read it.

## 3. Pick the Core SDK

By default the project builds against the released GliaCoreSDK xcframework pinned in `WidgetsDependencies/Package.swift` (the version is in its `releases/download/<version>/GliaCoreSDK.xcframework.zip` URL). `scripts/local-core enable [path]` builds Core from a local `ios-sdk` checkout instead (default `../ios-sdk`). `scripts/local-core disable` goes back, and `scripts/local-core status` shows which is on. It writes an untracked manifest, so no tracked file changes.

- After switching, resolve the packages again before the build: `xcodebuild -resolvePackageDependencies -workspace GliaWidgets.xcworkspace -scheme GliaTestApp -derivedDataPath "$TMPDIR/test-app-dd"`. If the build then fails with stale module errors, delete `"$TMPDIR/test-app-dd"` and build again.
- If the build fails against the released Core with a missing Core member, the Widgets branch uses unreleased Core API. Build with local Core on `ios-sdk` `origin/development`, and say so in the report.
- For the "my change" check, the app and SDK paths are `GliaWidgets GliaTestApp`, and the Core checkout is the one `scripts/local-core status` names, or `../ios-sdk`.
- Before you switch, record what `scripts/local-core status` prints, and put it back at the end.

## 4. Authentication

- If `GLIA_JWT` is missing, ask the user to add it to `local.properties` (step 2). No rebuild is needed.
- The login dialog is not prefilled. Tap Authenticate (`main_toggle_authenticate_button`). The dialog "Add JWT authentication token" has the field `authentication_id_token_textfield` and the button `create_authentication_alert_button`. Get the token in through the simulator pasteboard, never by typing it:
  1. With the dialog open and the field still empty, list the screen once. Note the field's ref.
  2. Copy the token without printing it: `. .claude/skills/test-app/scripts/load-config.sh; printf '%s' "$GLIA_JWT" | xcrun simctl pbcopy <udid>`.
  3. Tap the field, then tap it again to show the edit menu. List the screen: the field is still empty, so this is safe. Note the refs or positions of "Paste" and of `create_authentication_alert_button`. The keyboard moves the dialog, so take the positions from this list, not from step 1.
  4. Tap "Paste". If iOS asks "Allow Paste", allow it. Then tap the create button by the position from step 3. Do not list the screen between Paste and the create tap, because the field now holds the token.
  5. Empty the pasteboard: `printf '' | xcrun simctl pbcopy <udid>`.
  6. List the screen. The button now reads "Deauthenticate", and the dialog is gone.
  This flow has not been run against a real token yet. If a step does not work, stop and tell the user. Do not fall back to typing the token.
- On a real device the pasteboard trick does not work. Ask the user to authenticate on the phone themselves.

Secure Conversations: tap `main_secure_messaging_button`. It opens the welcome screen. Read the screen to find the message field, the send button and the button that opens the conversation, and tap them by id or label. For an attachment test, first put a harmless file on the simulator, the app icon from the repo: `xcrun simctl addmedia <udid> GliaTestApp/Assets.xcassets/AppIcon.appiconset/512x512_light.png`. It lands in Photos, so pick it from the photo library in the attachment picker.

## 5. Build, install and launch

Build the Debug configuration for the simulator. Keep one derived data folder for the session, so later builds are incremental:

```
xcodebuild build -workspace GliaWidgets.xcworkspace -scheme GliaTestApp -configuration Debug \
  -destination "platform=iOS Simulator,id=<udid>" -derivedDataPath "$TMPDIR/test-app-dd" \
  > "$TMPDIR/app-build.log" 2>&1; echo $?
xcrun simctl install <udid> "$TMPDIR/test-app-dd/Build/Products/Debug-iphonesimulator/GliaTestApp.app"
. .claude/skills/test-app/scripts/load-config.sh
SIMCTL_CHILD_CONFIGURATION_URL="gliatestapp://configure?site_id=${GLIA_SITE_ID}&env=${GLIA_REGION:-beta}&queue_id=${GLIA_QUEUE_ID}" \
  xcrun simctl launch --terminate-running-process <udid> com.glia.GliaTestApp
```

Keep the `load-config.sh` line and the launch in one command, so the launch sees the values (step 2). Capture the `xcodebuild` exit code as shown, because piping into `tail` hides a failure. On a failure, read the `error:` lines of the log.

- `simctl launch` right after a boot can leave the app behind the home screen. Check with `mobile_get_foreground_app`, and launch again if needed.
- The first `gliatestapp://` URL opened with `simctl openurl` on a simulator shows the system dialog "Open in “Glia Test”?". Tap "Open". The launch variable does not trigger it.

On the main screen, the SDK starts only when you tap the configure button (`main_configure_sdk_button`, top left). While it works, its id is `main_configure_sdk_button_loading`. On success its label is "Verified" (a check mark). An `xmark` icon means it failed. Then Authenticate if the scenario needs it (step 4), then start the flow: `main_chat_button`, `main_audio_button`, `main_video_button` or `main_secure_messaging_button`. "The app starts" means configure succeeds. An error alert or a crash is a failure.

In a chat, type into `chat_textView` and tap `chat_sendButton`. To end it from the app, tap `header_end_button` and confirm the end alert (`alert_confirmation_endEngagement`) with `alert_positive_button`. The site may then show a survey. Dismiss it with `survey_cancel_button`. The More menu (`main_actions_menu`) also has "End Engagement", "Resume Engagement" and "Clear Session". Its items have icon names as ids, so tap them by label.

## 6. Pick where to run

| Target | Good for | Not for |
|---|---|---|
| Simulator | UI, chat, secure conversations, GVA, Call Visualizer, Live Observation, most flows | Calls where the operator must hear the visitor, video from the visitor's camera (the simulator has none) |
| Real device | Calls with audio and video, final checks | Quick checks, because it needs signing and the user's hands |

Pick the target in this order. Ask only where a step says so:

1. Run `check-env.sh devices`.
2. A call where the operator must hear or see the visitor needs a real device. If none is paired, ask the user to connect one.
3. One booted simulator: use it. Several: ask which one, by name. Name a simulator by its device type and iOS version from `xcrun simctl list devices booted`.
4. None booted: use an existing iPhone simulator on the newest iOS runtime. Boot it with `xcrun simctl boot <udid>` and `xcrun simctl bootstatus <udid> -b`, and open the Simulator app with `open -a Simulator`. At the end, shut down a simulator you booted with `xcrun simctl shutdown <udid>`.
5. No iPhone simulator at all: ask the user to create one in Xcode, Window, Devices and Simulators.

Never use a simulator whose name starts with "Harness". Those belong to the glia-mobile-loop harness, which boots, erases and shuts them down on its own. Ask the user if no other simulator exists.

A real device needs a signed build: `-destination "platform=iOS,id=<device id>"` and the user's development team (`DEVELOPMENT_TEAM=<team>` on the `xcodebuild` line, which the user gives you). Install with `xcrun devicectl device install app --device <device id> <path to the .app>`, and launch with `DEVICECTL_CHILD_CONFIGURATION_URL="gliatestapp://configure?..." xcrun devicectl device process launch --device <device id> com.glia.GliaTestApp`, with the URL built from the variables as in step 5, after sourcing `load-config.sh` in the same command. mobile-mcp can drive a real iPhone only with its device agent installed, which this skill has not tried. Without it, the user taps on the phone, and you follow along with the logs (step 8). Neither device flow has been run with this skill yet. Say so in the report.

## 8. Observe: temporary traces and live logs

Write temporary traces with `NSLog("TEMP_TRACE ...")`. In Swift, `print` writes only to standard output, which the system log does not get. The repo rule against `print` and plain logging covers committed code only.

On a simulator, read them with:

```
xcrun simctl spawn <udid> log stream --style compact --predicate 'eventMessage CONTAINS "TEMP_TRACE"'
```

Stream it to a file in `$TMPDIR` in the background, and stop it when done. Always keep the `TEMP_TRACE` predicate, or a narrow one the question needs. An unfiltered stream of the app holds Core's socket frames and chat text.

- A Core worktree goes next to the checkout, for example `../ios-sdk-trace`. The pin's tag is the version in `WidgetsDependencies/Package.swift`.
- Link the worktree with `scripts/local-core enable ../ios-sdk-trace`, then resolve the packages (step 3). The first build compiles all of Core and is slow. At the end, put back what `scripts/local-core status` showed before (step 3) and remove the worktree.

Live logs on a real device: launch the app with `xcrun devicectl device process launch --console ...` (step 6) and filter its output to `TEMP_TRACE`. This has not been tried with this skill yet.

For background behavior on a simulator: send the app home with `mobile_press_button` and `HOME`, and bring it back with `xcrun simctl launch <udid> com.glia.GliaTestApp`. Without `--terminate-running-process` this only brings it to the front.

## 9. Live Observation and the engagement path

- Pause and resume: the More menu (`main_actions_menu`) has "Show Sensitive Data" (`main_sensitiveData_button`). Opening that screen pauses Live Observation. Closing it with `sensitiveData_close` resumes it (`GliaTestApp/Views/SensitiveData/SensitiveDataView.swift`). It needs an ongoing engagement.
- The "Before We Continue" dialog is an SDK alert. "Allow" is `alert_positive_button` and "Cancel" is `alert_negative_button`. The visitor is not queued until Allow is tapped.

The flag is `FeatureFlagManager.isConnectorsEnabled` in Core (`GliaCoreSDK/GliaCoreSDK/Utilities/FeatureFlag/FeatureFlagManager.swift`): `getFlag(.iosEnableWebConnectors) && getFlag(.backendEnableWebConnectors)`. To force a path, link a Core worktree on the pin's tag (step 8), and make the getter run `NSLog("TEMP_TRACE connectors forced=false")` and return `false` for legacy, or `true` for interactions. Confirm on the simulator that the `TEMP_TRACE connectors forced=...` line shows in the log stream before you trust the result. Core has no known log line that tells which path the server picked on released Core. So without a forced path, report the path as "not checked".

At the end, put back the `local-core` state from before (step 3).

## 10. GVA and transfers

The SDK models GVA replies in `GliaWidgets/Sources/ViewModel/Chat/Data/Gva.swift` and draws them from `ChatViewModel+GVA.swift`. GVA views have no fixed ids. Find them by their text. A new `GLIA_QUEUE_ID` needs only a relaunch with the new launch variable, after an uninstall if the old visitor stays (step 2). After a URL button opens Safari, bring the app back with `xcrun simctl launch <udid> com.glia.GliaTestApp`. A broadcast event shows the alert `alert_unsupported_gva_broadcast`.

## 11. Call Visualizer

- After configure, tap "Show Sheet" under Call Visualizer (`main_visitor_code_alert_button`) for the code in a dialog, or "Embedded View" (`main_visitor_code_embedded_view_button`) for the code in a view.
- The digits are `visitor_code_number_slot_at_index_0`, `_1` and so on. Read them in index order. The code view also has `visitor_code_refresh_button`, and the dialog has `visitor_code_alert_close_button`.
- "Allow" in the permission dialog is `alert_positive_button`.
- To end it from the app, tap More (`main_actions_menu`), then "End Engagement".

## 12. Push notifications

Not run with this skill yet. Say so when the user asks for a push test, and report every finding as unverified.

1. Push keys: none. The Debug build always registers for sandbox APNs (`AppState.applyPushNotificationConfig`).
2. The site must have push set up for APNs sandbox with the bundle ID `com.glia.GliaTestApp`.
3. A target that can receive pushes: a real device, or a simulator on an Apple Silicon Mac (Xcode 14 and later give it a real APNs token).
4. The notification permission. The app asks when the SDK starts or on authentication. Allow it in the system dialog. After an uninstall, iOS asks again.

Send the app to the background with `mobile_press_button` and `HOME`. Do not swipe it away in the app switcher. On a simulator, a banner shows the known text, such as `push check 1`, so you can tap it by that label. On a simulator, the notification list holds only simulator notifications, so reading it is fine. On a real device, the user taps it.

When no notification arrives within a minute, check in this order:

1. The app was in the foreground.
2. The permission is off: the app's entry in the iOS Settings app, Notifications.
3. The target cannot get pushes (item 3 above).
4. None of the above: the site's push setup, or a sandbox or production mismatch.

## 13. How to behave during a device test

System permission dialogs (notifications, camera, microphone) belong to iOS, not to the app. They show in the screen list with their button labels, such as "Allow". Tap by label.
