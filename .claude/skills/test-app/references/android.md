# Android

The Android part of the test-app skill. `SKILL.md` has the shared order, rules and report. The steps below have the same numbers.

The test app is in `app/` (the example app). Paths below are from the root of the Android Widgets repo. The Core checkout is `../android-sdk` unless `dependency.coreSdk.path` says otherwise.

Drive devices with the `android` CLI as `.claude/CLAUDE.md` ("Device work") describes. Read the screen with `android layout`, act by selector, and anchor `id=` selectors with a regex such as `id=/:id\/mute_button$/`, because selectors match substrings.

Gradle locks the build, so build once before you start any runner.

## Check the environment first

`check-env.sh` here checks the Android SDK, java, a JDK 21, `adb`, `emulator` and the `android` CLI. It also counts connected devices and AVDs, and prints no serials or AVD names.

- Guide each fix of a missing row with `README.md`, "Development setup". Link the README and do not copy its steps.
- An `ok` row with a "not on PATH" note is fine. Call the tool by the path the note gives, and do not ask.
- The `emulator` row matters only when the target is an emulator.
- If the `android` CLI is missing, tell the user it is optional but helps. `android layout` prints a compact screen, and `android input tap` acts by selector. Without it, you read a raw XML dump and tap by coordinates, which costs more tokens and more retries. apksim needs the CLI. Ask once whether they want to install it (`README.md`, "Development setup", step 4).
- If they would rather not, fall back to `adb`: read the screen with `adb shell uiautomator dump /sdcard/ui.xml` and `adb pull`, then `adb shell input tap X Y` at the centre of the element's bounds. Never pull a dump while the Authenticate dialog or the Settings screen is open, because the dump holds the token or the IDs. apksim is out without the CLI.
- To confirm the Authenticate dialog without the CLI, do not press keys blindly. The dialog has a Clear button, and a wrong press wipes the token. Find the confirm button on the device instead, and print only its bounds:

```
adb shell 'uiautomator dump /data/local/tmp/ui.xml >/dev/null; grep -o "resource-id=\"android:id/button1\"[^>]*" /data/local/tmp/ui.xml | grep -o "bounds=\"[^\"]*\""; rm -f /data/local/tmp/ui.xml'
```

  The dump never leaves the device. The first `grep` keeps only the button1 node, because a node's attributes contain no `>`. The second keeps only its `bounds`. Then tap the centre: for `bounds="[x1,y1][x2,y2]"`, run `adb shell input tap <(x1+x2)/2> <(y1+y2)/2>`.

## 1. Pick the environment

`app/build.gradle` defaults `GLIA_REGION` to `beta`. `eu` and `us` become the predefined regions. Every value other than `us` and `eu` becomes `Region.Custom(value)` (`ExampleAppConfigManager.regionFromSetting`).

## 2. Check the config

All config lives in `local.properties` (gitignored) or in environment variables. The app reads it at build time (`app/build.gradle`, `initEnvProperty`). Use only these. It keeps setup the same for everyone, avoids hidden state, and keeps environment details out of this public repo.

A key in `local.properties` wins. The build reads the environment variable only when the key is missing from `local.properties`. So `GLIA_SITE_ID=... ./gradlew ...` changes nothing when `local.properties` has `GLIA_SITE_ID`.

- The `FIREBASE_*` keys are needed only for a push test (step 12).
- A config row's source is `local.properties` or `env`. `empty` means the key is in `local.properties` with no value. It still wins, so the build uses the empty value.
- Changing a value needs a rebuild, because it becomes a string resource.

**Saved settings beat the build config.** The app saves the region, site ID, queue ID and JWT in its preferences, and a saved value wins over the built one (`ExampleAppConfigManager.createDefaultConfig`, `MainFragment.authToken`). So after an environment change, a rebuild alone still talks to the old environment. Clear the app data after installing:

```
adb shell pm clear com.glia.exampleapp.debug
```

The app also has a deep link, `glia://widgets/secret?site_id=...&queue_id=...&base_domain=...`, parsed in `ExampleAppConfigManager.obtainConfigFromDeepLink`. Do not use it for config unless the user asks for it. Know these limits if they do:

- Only the `/secret` path works. While the SDK is not initialized, any other path throws a `RuntimeException` and the app crashes.
- It always uses `Region.Custom(base_domain)`. Without `base_domain` it falls back to the app's built-in acceptance domain (`ExampleAppConfigManager.ACCEPTANCE_DOMAIN`).
- The app reads the link only while the SDK is not initialized, so stop the app first. On the device shell, quote the URL so `&` does not split it.

## 3. Pick the Core SDK

By default Widgets builds against the released Core pin (`dependency.coreSdk.version` in `version.properties`). With `dependency.coreSdk.useDirect=true` in `local.properties`, or `CORE_SDK_USE_DIRECT=true` in the environment (only `true` turns it on), it builds against the local Core working tree instead (`../android-sdk`, or `dependency.coreSdk.path`). This is "local Core" in `SKILL.md`; the Android repo calls it direct Core. `local.properties` wins over the environment (`scripts/direct-core.gradle`). The "Core SDK" row of `check-env.sh` also shows whether the direct path exists.

- For the "my change" check, the app and SDK paths are `widgetssdk app`, and the Core checkout is `../android-sdk`.
- Direct Core reaches only the debug build. The release build of the test app uses the SDK SNAPSHOT from mavenLocal, and that SNAPSHOT is built against the released Core pin (`widgetssdk/build.gradle`, `releaseImplementation`). Use debug for Core changes.

## 4. Authentication

- If `GLIA_JWT` is missing, ask the user to add it to `local.properties` or the environment, then rebuild.
- The Authenticate dialog is prefilled with the saved token or the built `GLIA_JWT` (`MainFragment.kt`, `jwtInput.setText(authToken)`), so only confirm it. `android layout` prints every text field, so reading the layout while the dialog is open puts the token in your output. Do not read it then. Tap the confirm button by id, and discard what the tap prints: `android input tap "id=/android:id\/button1$/" >/dev/null; echo $?`. `android input tap` prints the matched node as JSON. Do the same for every tap while the dialog is open, and keep only the exit code. The dialog is built in code (`MainFragment.showAuthenticationDialog`), and its "Authenticate" button is the standard positive button.
- `pm clear` also drops a saved token, so the built `GLIA_JWT` applies again.
- The app's Settings screens show the site ID, queue ID and region ("SDK Basic Settings", `app/src/main/res/xml/sdk_basic_prefs.xml`). Do not read them with `android layout`.

Secure Conversations: in the test app, "Start new messaging flow" always opens the welcome screen, even when a conversation exists. Send from there: type into `message_edit_text` and tap `btn_send_message`. To open the conversation, tap "Check Messages": `btn_check_messages` on the welcome screen, or `btn_check_messages_confirmation_screen` on the confirmation screen after a send. Anchor these ids, because `btn_check_messages` also matches the longer one. For an attachment test, first put a harmless file on the device, the app's own launcher icon: `adb push app/src/main/res/mipmap-xxxhdpi/ic_launcher.png /sdcard/Download/`. Then pick it through Browse in the attachment picker. The `android` CLI cannot push files.

## 5. Build, install and launch

| Build | Package | Notes |
|---|---|---|
| debug | `com.glia.exampleapp.debug` | Uses `:widgetssdk` directly, and direct Core when it is on. Use it for daily checks. |
| release | `com.glia.exampleapp` | Strict R8 with no app keep rules, like an integrator's app. The build first publishes the SDK as a SNAPSHOT to mavenLocal. Always uses the released Core. |

```
./gradlew :app:assembleDebug > "$TMPDIR/app-build.log" 2>&1; echo $?
adb devices -l
android run --device=<serial> --apks=app/build/outputs/apk/debug/app-debug.apk
```

Capture the Gradle exit code as shown, because piping into `tail` hides a failure. `android run` installs and launches in one step. When the app is already installed, run `pm clear` (step 2) and then a single `android run`. On a first install, `pm clear` needs the installed app, so run `android run`, then `pm clear`, then `android run` again. When more than one device is connected, pass `--device=<serial>` to every `android` command and `-s <serial>` to `adb`. The CLI has no command that lists connected devices, so take the serial from `adb devices -l`. Use the release build when the question is about shrinking or obfuscation. A crash there that debug does not show points to a missing SDK consumer rule, not to `app/proguard-rules.pro`.

On the main screen, the SDK starts only when you tap "Init Glia Widgets SDK". "Authenticate" stays hidden until then (`MainFragment.setupAuthButtonsVisibility`). So the order is: Init, then Authenticate if the scenario needs it, then start the flow. "The app starts" means Init succeeds and the Authenticate button appears. An error toast or a crash is a failure.

The first chat start after `pm clear` shows the dialog "Screen Overlay Permissions Required". Its Ok button opens the system Settings. There, tap the app, then "Allow display over other apps". Come back with `android input key back` twice. Faster: run `adb -s <serial> shell appops set com.glia.exampleapp.debug SYSTEM_ALERT_WINDOW allow` after the install and after every `pm clear`. On an Android 17 emulator this kept the dialog from showing.

To end a chat from the app, tap `end_button` and confirm "End Engagement?" with `accept_button`. The site may then show a survey. Dismiss it with `btn_cancel`.

## 6. Pick where to run

| Target | Good for | Not for |
|---|---|---|
| apksim (experimental) | Only the scenarios in "What apksim covers" (`apksim.md` in this folder): app start and SDK init, a screen's look, a chat reaching the queue. A warm start takes under 0.5 s. | Push, calls, the chat bubble, network switching, background behavior |
| Emulator | UI, chat, secure conversations, push on a Google Play image (step 12), most flows | Calls where the operator must hear the visitor |
| Real device | Calls with audio and video, final checks | Quick checks, because it is slower to set up |

Pick the target in this order. Ask only where a step says so:

1. Run `check-env.sh devices`, and run it again after the user plugs in a phone. Take serials from `adb devices -l`. Name a phone by the `model:` field there. Name an emulator by its AVD name from `adb -s <serial> emu avd name`, which prints the name and then `OK`. An emulator's `model:` is a system image name such as `sdk_gphone16k_arm64`.
2. A call where the operator must hear the visitor needs a real device. If none is connected, ask the user to connect one. Push, network switching and background behavior rule out apksim.
3. One device or emulator connected: use it, and name it in the report as item 1 says.
4. Several connected: ask which one, by name, for example "Pixel 8" or "emulator Pixel_6". Keep serials out of the report. A running apksim shows twice, as `127.0.0.1:5585` and `emulator-5584`, so count it once.
5. None connected but an AVD exists: list them with `android emulator list`. With one, boot it with `android emulator start <name>`. With several, ask which one. The command returns when the emulator is ready, and gives up after 5 minutes. Then stop and tell the user. At the end, stop an emulator you started with `android emulator stop <name>`. Without the CLI, list with `emulator -list-avds` and boot with `emulator -avd <name>` in the background. Then run `adb wait-for-device` and poll `adb shell getprop sys.boot_completed` every few seconds until it prints `1`, for at most 5 minutes. Stop it with `adb -s <serial> emu kill`.
6. No device and no AVD: for a quick check that apksim covers, use apksim if it works. It works when `ANDROID_CLI_APKSIM=1 android --no-metrics apksim -- --help` succeeds and the host is an Apple Silicon Mac or Linux x86_64. Otherwise ask the user to create an AVD in Android Studio's Device Manager. apksim is never required, so do not offer it when it does not work.

An AVD comes before apksim, because apksim is experimental.

Whenever you pick apksim, send the user this message before the build. Send it word for word. Replace only the bracketed line with the "Covered" list from "What apksim covers" in `apksim.md`, because the user must see it:

> No device or emulator is available, so I will use apksim. apksim is experimental and not yet stable. It runs the app on this computer without an emulator.
> It has only been checked for these scenarios:
> [paste the "Covered" list from references/apksim.md here]
>
> It does not cover push, calls, the chat bubble, network switching or background behavior. For those, connect a phone or create an AVD.

The user may say no and connect a phone instead. Then go back to item 3.

The usual `android layout`, `android input` and `android screen capture` commands fail on apksim. Read `apksim.md` before you use it. In the report, write `apksim (experimental)` as the device. A scenario outside "What apksim covers" gets "not covered on apksim".

Emulator pitfalls:

- The host microphone is not reliable in an emulator call. On macOS it can hang the emulator, or go silent about one minute into a call with no SDK event. Use a real device whenever the operator must hear the visitor.
- With `hw.audioInput=no` in the AVD's `config.ini`, calls still connect, but the visitor sends silence.
- `adb emu network speed <profile>` (for example `gsm`) shapes only the cellular link. Turn Wi-Fi off first with `adb shell svc wifi disable`. `adb emu network delay` had no measurable effect.
- To reproduce call reconnect races (a REINVITE or a duplicate INVITE), turn Wi-Fi and mobile data back on together: `adb shell 'svc wifi enable; svc data enable'`. Wi-Fi then validates twice within about 600 ms.

## 8. Observe: temporary traces and live logs

Write temporary traces with plain `android.util.Log.d("TEMP_TRACE", ...)` or `println("TEMP_TRACE ...")`. The Widgets `Logger`, for example, adds the prefix "Glia Widgets: ". The repo rule against `android.util.Log` covers committed code only.

Read them with `adb -s <serial> logcat -v time | grep --line-buffered TEMP_TRACE`. `println` lines arrive under the tag `System.out`, which is why the filter is on the text, not the tag.

- Traces in Core need direct Core and the debug build (step 3).
- A Core worktree goes next to the checkout, for example `../android-sdk-trace`. The pin's tag comes from `dependency.coreSdk.version` in `version.properties`.
- Link a worktree with `dependency.coreSdk.useDirect=true` and `dependency.coreSdk.path=<worktree>` in `local.properties`. The first build from a fresh worktree compiles all of Core and is slow. At the end, remove those two lines and the worktree.

Live logs: clear the buffer with `adb -s <serial> logcat -c`. Then stream `logcat` to a file in `$TMPDIR` in the background. Never stream the Core tag `Glia:PhoenixChannelsClient` (`SOCKET_LOGGER_TAG` in Core). A debug build of Core (direct Core) logs whole socket frames under it, chat text included.

For background behavior, also read what Android does to the app process. Android 12 and later log it in the events buffer when they freeze, unfreeze or kill a process: `adb -s <serial> logcat -b events | grep -E 'am_freeze|am_unfreeze|am_proc_died'`. A socket that closes right after `am_freeze` points to the OS, not to Core closing it.

## 9. Live Observation and the engagement path

- With the observation indication setting on, the app shows the visitor a snackbar when it starts (`LiveObservationPopupUseCase`).
- Pause and resume: the test app toolbar has `lo_pause` and `lo_resume`, which call `GliaWidgets.getLiveObservation()`. They show on the main screen only during an engagement. Tap them by anchored id, for example `android input tap "id=/:id\/lo_pause$/"`.
- Bring the app back from the background with `adb -s <serial> shell monkey -p com.glia.exampleapp.debug -c android.intent.category.LAUNCHER 1`.

`FeatureFlagManager.isConnectorsEnabled()` picks the path: interactions only when two server flags are both on. To force a path, hardcode it in Core:

1. Add a Core worktree on the pin's tag and link it as direct Core. Use the debug build (step 3) and link with `useDirect` and `path` (step 8). Do not edit the user's own checkout when it holds other work. When `dependency.coreSdk.path` does not exist, `scripts/direct-core.gradle` prints a red warning and the build uses the released Core instead. So before the device run, read the build log: the "Core SDK path:" line must name the worktree, and the line "The project is configured to use the Core SDK directly, but the provided path does not exist!" must be absent.
2. Make `isConnectorsEnabled()` print `println("TEMP_TRACE connectors forced=false")` and return `false` for legacy, or `true` for interactions.
3. Confirm the path on the device. Do not assume the hardcode took effect: `adb -s <serial> logcat -v time | grep --line-buffered -E 'TEMP_TRACE|Interaction API gate'`. Core logs `Interaction API gate (connectors flag)=false` (tag `LiveInteractionRepository`) on the legacy path, and `=true` on the interactions path. On released Core, this line alone tells which path the server picked.

At the end, undo the link by removing the two `local.properties` lines.

## 10. GVA and transfers

The SDK picks the view from the metadata in `MapGvaUseCase`. The button decides what a tap does in `DetermineGvaButtonTypeUseCase`.

| Reply type | View |
|---|---|
| `plainText` | An operator bubble |
| `quickReplies` | A bubble, plus chips in `gva_quick_replies_layout` above the input |
| `persistentButtons` | A bubble with `message` and buttons in `buttons_recycler_view` |
| `galleryCards` | Cards in `card_recycler_view`, each with `image`, `title`, `subtitle` and buttons |

A new `GLIA_QUEUE_ID` needs a rebuild and `pm clear` (steps 2 and 5). After a URL button opens outside the app, come back with the monkey command from step 9. A broadcast event shows the toast "This action is not currently supported on mobile."

## 11. Call Visualizer

- After Init, tap "Show Visitor Code" (`visitor_code_button`). With `visitor_code_switch` off the code shows in a dialog, and with it on in a view on the main screen.
- The code is the one-character texts inside `codeView`, in order.
- The permission dialog is "Before We Continue". A request nobody answers ends with the snackbar "The engagement request is timed out."
- When the engagement starts, the app shows the "Event: EngagementStarted" toast, and the menu shows "Ongoing Engagement".
- To end it, tap "End engagement" (`end_engagement_button`). The menu then shows "Engagement Ended".

## 12. Push notifications

Check these before the build:

1. Firebase keys, from the config rows. The debug build needs `FIREBASE_PROJECT_ID`, `FIREBASE_API_KEY` and `FIREBASE_APP_ID_DEBUG`. The release build reads `FIREBASE_APP_ID` instead of `FIREBASE_APP_ID_DEBUG`. The app starts Firebase from these keys (`Application.initFirebase`), not from a `google-services.json`. Ask the user to add a missing key, as in step 2.
2. The site must have push set up for the same Firebase project as `FIREBASE_PROJECT_ID`.
3. A target with Google Play services: a real device, or an emulator with a Google Play system image. Never apksim. Run `adb -s <serial> shell pm list packages com.google.android.gms`. It must print the line `package:com.google.android.gms`. The filter matches substrings, so look for that exact line. Without it, ask the user for another device or AVD.
4. The notification permission, on Android 13 and later. Grant it after the install and after every `pm clear`, because clearing the app data can reset it: `adb -s <serial> shell pm grant com.glia.exampleapp.debug android.permission.POST_NOTIFICATIONS`. The main screen toolbar then shows "PN permission: Granted". The overflow menu item "Request Push Notifications Permission" asks for it in the app.

Send the app to the background with `android input key home` before the push. Do not force-stop it or swipe it away, because Android delivers no push to a force-stopped app. A Secure Conversations notification always shows the fixed text "New message" from the push, not the operator's text.

Check that the notification is there without reading its text:

```
adb -s <serial> shell cmd notification list | grep -F '|com.glia.exampleapp.debug|'
```

Each line is a notification key, `user|package|id|tag|uid`, with no title or text. The SDK draws the Secure Conversations notification with id 3. Then open the shade with `adb -s <serial> shell cmd statusbar expand-notifications` and tap it by its known text: `android input tap "text=New message"` for Secure Conversations, or `android input tap "text=push check 1"` for a live chat. The chat screen must open (`chat_recycler_view` in `android layout`). If the tap fails, report the notification as shown and the tap as not checked.

- Never run `dumpsys notification --noredact`, because it prints the notification text.

When no notification arrives within a minute, check in this order:

1. The app was in the foreground.
2. Firebase: `adb -s <serial> logcat -d | grep -E 'Failed to find Firebase credentials|FCM registration token failed|Registering with FCM failed'`. The first line means the build has no Firebase keys. The others mean the device could not register with Firebase, for example without Google Play services or with wrong keys.
3. The toolbar shows "PN permission: Not Granted".
4. Google Play services are missing on the target.
5. None of the above: the site's push setup or a Firebase project mismatch.

## 13. How to behave during a device test

The Android notification permission button is `permission_allow_button`.
