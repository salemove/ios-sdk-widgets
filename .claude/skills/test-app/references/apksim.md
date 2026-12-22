# apksim

`android apksim` runs one APK on a Mac (Apple Silicon) or Linux x86_64 host without an emulator or VM. It runs Android 17 (API 37) with fake system services. It is a hidden, experimental part of the `android` CLI (version 0.1.0 in CLI 1.1.17205650), and Google has not documented it. Check these notes again after each `android update`.

## What apksim covers

apksim is experimental and not yet stable. This list is the one source for its scope. `android.md` (step 6) and `README.md` sum it up in a few words, so update them when the list changes.

Covered: checked on 2026-12-16 with the debug test app on beta.

- App start and SDK init, the deep link included
- How a screen looks
- A chat reaching the queue with the consent dialog, and leaving the queue

Not covered:

- Push. Registration fails, because apksim has no Google Play services.
- Calls, the chat bubble, network switching and background behavior. Nobody has tested them.

Run anything not covered on an emulator or a real device. On apksim, report it as "not covered on apksim", never as passed. In the trial, the first start took about 3 s and later ones under 0.5 s. The engine used about 0.6 GB.

## Run commands

Every command needs `ANDROID_CLI_APKSIM=1`. Below, `sim` means:

```
ANDROID_CLI_APKSIM=1 android --no-metrics apksim --
```

Read the real help first: `sim --help`.

## Start it as an adb device

```
sim adbd --port 5585 --headless --instance glia &   # record the PID
adb connect 127.0.0.1:5585
adb -s 127.0.0.1:5585 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s 127.0.0.1:5585 shell pm clear com.glia.exampleapp.debug
sim am --instance glia force-stop com.glia.exampleapp.debug
adb -s 127.0.0.1:5585 shell am start -W -n com.glia.exampleapp.debug/com.glia.exampleapp.LauncherActivity
```

Clear the app data before the first launch, also on a fresh instance. An old `glia` instance in `~/.apksim` can keep saved settings from an earlier run, and those beat the build config. When the app was running, `pm clear` leaves it running on apksim, so always run the `force-stop` right after it. On a first launch the app is not running yet, and `force-stop` exits with code 3 ("nothing is listening on control.sock"). That is fine.

The device also shows up as `emulator-5584` in `adb devices`. It is the same device.

## Commands that fail, and what to use instead

The `android` UI commands need an instrumentation server that apksim cannot run. Each one fails, mostly after a 30 s timeout. The device shell is a small subset (`pm`, `am`, `settings`, `getprop`, `wm`, `input`, `ls`, `echo`).

| Fails | Use instead |
|---|---|
| `android layout` | `sim ctl glia dump-views > "$TMPDIR/views.json"` (JSON with text, id and bounds for every view) |
| `android screen capture` | `sim screenshot glia "$TMPDIR/out.png"` |
| `android input tap "text=..."`, `adb shell input tap` | `sim input glia tap X Y`. Get X Y with `python3 -I .claude/skills/test-app/scripts/views.py "$TMPDIR/views.json" "<text, description, id or resource id>"`. It picks the match in the topmost window, so a dialog wins over the screen behind it |
| `android input key back` | `sim input glia key BACK` (on the main screen this closes the app) |
| `adb shell am force-stop <pkg>` | `sim am --instance glia force-stop com.glia.exampleapp.debug` |
| `am start -a VIEW -d ...` without a package | add `-p com.glia.exampleapp.debug` |
| `adb logcat` (not tested) | `sim logcat glia` |

Never read the views or take a screenshot while the Authenticate dialog or the Settings screen is open, because the dump and the image hold the token or the IDs. To confirm the dialog, dump the views and run `python3 -I .claude/skills/test-app/scripts/views.py "$TMPDIR/views.json" android:id/button1`. It prints only the coordinates to tap. Never run views.py without a label then, because that lists every text. Delete the dump right after with `rm "$TMPDIR/views.json"`.

Do not run `am instrument` against apksim. It replaces the running app and leaves a stray engine process.

## Stop and clean up

Stop only the processes you started, by PID. `sim adbd` starts a tree: `android-cli`, then `apksim`, then `apksim_engine`. Stop the children first. Then:

```
adb disconnect 127.0.0.1:5585
pgrep -fl "apksim|droidsim"   # should print nothing
```

`~/.apksim` holds every apksim instance, not only `glia`. Ask the user before you remove it with `rm -rf ~/.apksim`.
