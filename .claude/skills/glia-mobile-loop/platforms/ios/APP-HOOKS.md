# App hooks (phase 1) — contract for the harness

Branch `task-loop-app-hooks` (worktree `ios-sdk-widgets-task-loop`, based on origin/development), uncommitted.
Verified 2026-12-08 on simulator "iPhone 16" iOS 18.6, Xcode 26.3. "Proven" below means observed on that simulator;
"unit-tested" means covered only by unit tests; "unproven" needs a real site/operator.

## 1. Deeplinks

**Scheme deviation: use `gliatestapp://`, not `glia://`.** GliaTestApp's Info.plist registers only `gliatestapp`;
`glia` belongs to the old TestingApp. `xcrun simctl openurl <udid> "glia://..."` fails with OSStatus -10814
(no app for the scheme). The handlers ignore the scheme and route on the host, so every URL below works with
`gliatestapp://`. `glia://` was not added to GliaTestApp on purpose: with TestingApp also installed, iOS would pick
either app. `CONFIGURATION_URL=glia://configure?...` still works, because the app parses it itself (scheme ignored).

| URL | Effect |
|-----|--------|
| `gliatestapp://configure?site_id=..&env=beta\|us\|eu\|<url>[&queue_id=..]` | existing: stores configuration (does not configure the SDK) |
| `gliatestapp://widgets/settings` | existing: opens settings sheet |
| `gliatestapp://engagement/start?kind=chat\|audio\|video\|secure_messaging` | configures the SDK first if needed (auto-configure on, same as tapping the main buttons), then starts that engagement |
| `gliatestapp://engagement/end` | `Glia.endEngagement` |
| `gliatestapp://session/clear` | `Glia.clearVisitorData`; resets the engagement marker; auth marker re-read |
| `gliatestapp://auth/authenticate?token=<jwt>` | configures if needed, then `Glia.authentication(with: <behavior from settings>).authenticate(with: jwt, accessToken: nil)` |
| `gliatestapp://auth/deauthenticate` | configures if needed, then deauthenticate (stop-push flag from settings) |

- All actions are asynchronous. The URL handler returns immediately; read the markers (section 2) for the result.
- Bad input fails without crashing and sets `harness_last_error`: unknown kind or missing `kind` →
  `engagement_start_invalid_kind`; missing/empty token → `authenticate_missing_token`. Unknown host or path → ignored.
- The token is never logged by the app (the unknown-host log line now prints only the host). The URL itself does pass
  through `simctl`/LaunchServices.
- SDK flow mode (Callbacks / Async-Await setting) is respected for configure, end, auth.

**System confirmation dialog (open question answered): YES on iOS 18.6.** The first `simctl openurl` after install shows
a SpringBoard alert `Open in “Glia Test”?` with buttons `Cancel` / `Open`, even with the app in the foreground.
After tapping `Open` once, later `openurl` calls went straight to the app with no dialog — also after
`simctl uninstall` + `install` of the app (checked). So expect it once per simulator device (a new or erased device,
e.g. "Harness iPhone 16", will show it once). The URL is NOT delivered until `Open` is tapped. Handle it in setup:
one warm-up `openurl` (e.g. `gliatestapp://session/clear`), then tap
`XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]` if it exists. The dialog is not part of
GliaTestApp's accessibility tree.

**Console log file.** Launched with the environment variable `GLIA_HARNESS_CORE_LOG_FILE=<path>`, the app reopens
its standard output on that file (append, line-buffered) and, once the SDK is configured, sets the log level to
debug (`AppState+Harness.swift`). Off without the variable. `device-prepare` sets it; see `README.md` in this folder → App
console log. Lines printed before the hook runs (app launch) are not captured.

## 2. State markers (GliaTestApp only)

Three accessibility elements in a 3×1 pt transparent window above every SDK window (level `.alert + 2`, never key, no
root view controller, ignores touches). Read the accessibility **value**; label == identifier.

| Identifier | Values |
|-----------|--------|
| `harness_engagement_state` | `unconfigured`, `idle`, `queued`, `engaged_chat`, `engaged_audio`, `engaged_video`, `secure_messaging`, `ended`, `engaged_unknown` |
| `harness_auth_state` | `authenticated`, `unauthenticated` |
| `harness_last_error` | empty, or `<operation>_failed:<Type>[.<case>]` / a deeplink code (below) |

XCUITest: `app.otherElements["harness_engagement_state"].value as? String`.

Engagement state (derived from `Glia.onEvent` + Core's current engagement, polled every 0.5 s while an SDK engagement
screen exists):
- `unconfigured` — `Glia.configure` has not succeeded in this app run.
- `idle` — configured; no SDK engagement screen; nothing ended since the last start / `session/clear`.
- `queued` — SDK chat/audio/video screen exists (also while minimized to the bubble), no operator engagement yet.
- `engaged_chat|audio|video` — Core reports an active engagement; kind follows media upgrades.
- `secure_messaging` — Secure Messaging screen open, no live engagement.
- `ended` — an operator engagement took place and is gone (operator or visitor ended; ended-chat screen or survey may
  still be showing). Sticky until the next start or `session/clear`. Leaving the queue before an operator accepted goes
  back to `idle`, not `ended`.
- `engaged_unknown` — engagement with a kind the app cannot map (e.g. Call Visualizer); out of scope.

Auth state: set by the deeplinks and by the main-screen Authenticate button (both now share `AppState`). It does not
detect an authenticated session restored by Core at launch: after a relaunch it reads `unauthenticated` until the app
authenticates again.

Last error: cleared to empty when the next harness deeplink is handled; set when that action fails. Codes seen:
`engagement_start_invalid_kind`, `authenticate_missing_token`,
`configure_failed:GliaWidgets.GliaError.internalError` (fake site id),
`engagement_end_failed:GliaWidgets.GliaError.sdkIsNotConfigured`, `engagement_start_failed:launcher_unavailable`,
`authenticate_failed:<Type>`, `deauthenticate_failed:<Type>`, `authentication_failed:<Type>`.
Only payload-free enum cases are spelled out; other errors give only the type name (no server text, no PII).
Since actions are async, poll: an old error can still be shown until the new action finishes.

Proven: markers present and readable at launch, over the settings sheet, and over an SDK-presented modal (Call
Visualizer visitor-code sheet) while the main screen's elements had left the accessibility tree; values changed in
response to each deeplink. Unproven: `idle`/`queued`/`engaged_*`/`ended` against a live engagement (unit-tested only).

## 3. Identifiers in GliaWidgets

New:
- Chat message cells: `chat_message_visitor_<n>` / `chat_message_operator_<n>`, n = per-author ordinal from 0 in display
  order (history section first, then pending, then current messages). Visitor = sent + pending outgoing messages;
  operator = operator messages, choice cards, custom cards, GVA items. System messages, "operator connected",
  transferring, call-upgrade and dividers are not numbered. Computed on every accessibility read, so it stays correct
  when history is inserted above. The cell's **value** is the message text (GVA: displayed text). Also the existing
  inner element still has identifier == value == message text and label == "You"/operator name.
  XCUITest: `app.cells["chat_message_operator_0"].value as? String`. Note: history from earlier engagements
  (authenticated visitors) shifts the numbering. Unit-tested; unproven on a live chat (needs an operator).
- Alerts: `alert_root` on the alert's full-screen container, for every SDK alert (AlertViewController). The alert view
  keeps its specific identifier (below). Unproven live.
- Alert view identifiers added where there was none: `alert_unexpected_error`, `alert_media_source_not_available`,
  `alert_unsupported_gva_broadcast`.

Pre-existing, unchanged (useful for automation):
- Main screen: `screen_main`, `main_chat_button`, `main_audio_button`, `main_video_button`,
  `main_secure_messaging_button`, `main_toggle_authenticate_button`, `main_refresh_access_token_button`,
  `main_configure_sdk_button` (`main_configure_sdk_button_loading` while configuring), `main_settings_button`,
  `main_actions_menu`, `main_resume_button`, `main_visitor_code_alert_button`. Settings: `settings_*`
  (e.g. `settings_siteId_textfield`), `screen_settings_barButtonItem_done`.
- Chat: `chat_root_view`, `chat_textView`, `chat_sendButton`, `chat_messageContainerView`,
  `chat_textEntryPlaceholderLabel`, `chat_typingIndicator`, `chatTranscript_unreadMessageDivider_view`,
  `unread_message_indicator`, `bubble_view` / `on_hold_bubble_view` (minimized).
- Headers (chat and call): `header_end_button`, `header_close_button`, `header_back_button` (minimize),
  `header_view_title_label`.
- Call: `call_root_view`, `call_duration_label`. Call bar buttons keep their existing, text-derived identifiers
  `media_<value lowercased>_button` (English defaults: `media_mute_button`/`media_unmute_button`,
  `media_speaker_button`, `media_video_button`, `media_chat_button`, `media_minimize_button`). Caveats: localized/remote
  strings change them; the chat button with unread messages becomes `media_chat, 1 unread message_button`-style;
  disabled buttons have no identifier. Use `identifier BEGINSWITH 'media_chat'` etc. Not changed because external
  acceptance tests may depend on them.
- Alerts (alert view identifier): `alert_queue_closed`, `alert_queue_full`, `alert_expired_access_token`,
  `alert_close_engagementEnded` (operator ended), `alert_confirmation_leaveQueue`, `alert_confirmation_endEngagement`,
  `alert_confirmation_leaveCurrentConversation`, `unavailable_message_center_alert_identifier`; close button
  `alert_close_button`. Buttons:
  - confirmation alerts (leave queue, end engagement): `alert_positive_button` = confirm (leave/end),
    `alert_negative_button` = cancel.
  - leave-current-conversation alert: inverted — `alert_negative_button` = confirm, `alert_positive_button` = decline.
  - media upgrade offer: `alert_positive_button` = accept, `alert_negative_button` = decline.
  - live observation alert ("Before We Continue"): `alert_positive_button` = Allow, `alert_negative_button` = Cancel
    (added 2026-12-10). Shown right after a start; the visitor is NOT queued until Allow is tapped.
  - push-permission alert: buttons have no stable id; their identifier is the title
    (`Allow` / `Cancel`, `Allow` / `Not right now`). Left as is (may be used by acceptance tests).
  - camera/microphone settings alerts are system `UIAlertController`s: find by text.
- Survey: `survey_submit_button`, `survey_cancel_button`.
- Secure Messaging: `secureConversations_welcome_textView`, `secureConversations_welcomeSend_button`,
  `secureConversations_welcomeTitle_label`, `secureConversations_welcomeFilePicker_button`.

## 4. Build notes

Fresh worktree of origin/development:
- No CocoaPods any more (`Pods/` is only a leftover in old checkouts; nothing to restore). Dependencies are SPM via the
  local `WidgetsDependencies` package; `xcodebuild` resolves them (7–15 s with a warm `~/Library/Caches/org.swift.swiftpm`).
- **Released Core is not enough on current development.** With the pinned GliaCoreSDK 4.0.1 the build fails:
  `CoreSDKClient.Live.swift:144: value of type 'GliaCore.SecureConversations' has no member
  'fileUploadAvailabilityStreamForWidgets'` (commit 8a923ff0d needs an unreleased Core). Fix: build Core from an ios-sdk
  checkout at origin/development (has commit 4bd4142ec):
  `git clone --no-checkout <ios-sdk> <dir> && git -C <dir> checkout origin/development` (any non-owner copy), then
  `scripts/local-core enable <dir>` in the widgets worktree (writes an untracked, git-ignored
  `WidgetsDependencies/Package@swift-5.10.swift`). Check with `scripts/local-core status`. This stays needed until
  Widgets' pinned Core version is bumped.
- `SnapshotTests/__Snapshots__` is only needed for the SnapshotTests scheme (and the GliaTestApp scheme's test action,
  which runs SnapshotTests). Not needed for build or unit tests.
- GliaTestApp now uses Core's Widgets SPI (`@_spi(GliaWidgets) import GliaCoreSDK`,
  `GliaCore.sharedInstanceForWidgets.getCurrentEngagementForWidgets()`) for the engagement marker. Verified against
  ios-sdk origin/development (a432499d); not checked against released 4.0.1.

Commands (run in the worktree; `DD` = own derived data dir, `UDID` = "iPhone 16" iOS 18.6):
```
xcodebuild -resolvePackageDependencies -workspace GliaWidgets.xcworkspace -scheme GliaTestApp \
  -derivedDataPath "$DD" -scmProvider system
xcodebuild build -workspace GliaWidgets.xcworkspace -scheme GliaTestApp -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DD" -scmProvider system COMPILER_INDEX_STORE_ENABLE=NO
# app: $DD/Build/Products/Debug-iphonesimulator/GliaTestApp.app
xcodebuild test -workspace GliaWidgets.xcworkspace -scheme GliaTestAppTests \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DD" -scmProvider system COMPILER_INDEX_STORE_ENABLE=NO
xcodebuild test ... -scheme GliaWidgetsTests ...   # SDK unit tests (CI's main unit-test scheme)
xcodebuild test ... -scheme TestingAppTests ...    # tests the OLD TestingApp only, not GliaTestApp
```
Lint: `scripts/swiftlint.sh` only runs when `SHOULD_LINT_ON_PRECOMMIT=1` and only sees tracked, changed files; the
GliaWidgets target also runs SwiftLint (from the SwiftLintPlugins package) as a build phase. To lint a set of files the
way the pre-commit hook does: export `SCRIPT_INPUT_FILE_<i>` + `SCRIPT_INPUT_FILE_COUNT`, then
`swiftlint lint --use-script-input-files --use-alternative-excluding --config .swiftlint.yml`.

Install/launch:
```
xcrun simctl install $UDID "$DD/Build/Products/Debug-iphonesimulator/GliaTestApp.app"
SIMCTL_CHILD_CONFIGURATION_URL='glia://configure?site_id=<id>&env=beta&queue_id=<q>' \
SIMCTL_CHILD_SET_ANIMATION_ENABLED=false xcrun simctl launch --terminate-running-process $UDID com.glia.GliaTestApp
```
`CONFIGURATION_URL` is applied each time the scene becomes active (verified: site id shown in settings).
`simctl launch` right after booting the simulator once left the app in the background behind SpringBoard; launching
again brought it to the front. Check the foreground before driving UI.

Timing on this Mac (M-series, other builds running in parallel): resolve 7–15 s; first full GliaTestApp build with
local Core ~35 s (warm SPM cache); incremental 8–40 s; GliaTestAppTests build+run ~50 s; TestingAppTests ~21 s;
GliaWidgetsTests build+run ~71 s (752 tests; 1 failure in
`SecureConversationsTranscriptModelTests.testStartLoadsConfigurationAndChatHistoryAndGetUnreadMessageCount`, which
passed 5/5 when re-run alone — order-dependent/flaky, unrelated code). Disk: one derived data dir is ~2 GB; the volume ran out of space once during this work.

## 5. Test targets added

- New unit-test target `GliaTestAppTests` (host GliaTestApp, `BUNDLE_LOADER`), shared scheme `GliaTestAppTests`:
  handler tests (`GliaTestAppTests/DeeplinkService/`) and the engagement-state tracker (`GliaTestAppTests/Harness/`).
  TestingAppTests could not be used: it hosts the old UIKit TestingApp, which has its own, different deeplink classes.
- `GliaWidgetsTests/Sources/ChatView/ChatViewMessageAccessibilityTests.swift` for the message numbering.
