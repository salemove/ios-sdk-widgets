# platforms/ios/uitests/ — visitor-side XCUITest segments (phase 3)

A standalone Xcode project with ONE UI test bundle, `HarnessUITests`, that drives the already
running GliaTestApp by bundle id (`XCUIApplication(bundleIdentifier: "com.glia.GliaTestApp")`).
No target application and no host app: xcodebuild only builds and installs its generated
`HarnessUITests-Runner.app`. Nothing is added to `GliaWidgets.xcodeproj`.

| File | Purpose |
|------|---------|
| `HarnessUITests/Segments.swift` | the segments: one test method each, plus `testRunSteps` (a JSON list of steps) |
| `HarnessUITests/StepRunner.swift` | step implementations, polling, screenshots, result file, iOS identifier mapping |
| `HarnessUITests/Step.swift` | step / result types |
| `HarnessUITests.xcodeproj` | checked in; plain `xcodebuild` builds it, no extra tools |
| `generate-project.rb` | regenerates the project (needs the `xcodeproj` gem; predictable UUIDs, so the output is identical) |

Normally `scripts/scenario-run` builds and runs this for you. By hand:

```
DD=~/.glia-mobile-loop/dd/uitests
xcodebuild build-for-testing -project platforms/ios/uitests/HarnessUITests.xcodeproj -scheme HarnessUITests \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath $DD -scmProvider system
XTR=$(ls $DD/Build/Products/*.xctestrun)
TEST_RUNNER_HARNESS_VALUE='unconfigured|idle' TEST_RUNNER_HARNESS_SCREENSHOT=/abs/path/state.png \
  xcodebuild test-without-building -xctestrun "$XTR" -destination "platform=iOS Simulator,id=$UDID" \
  -only-testing:HarnessUITests/Segments/testExpectState -parallel-testing-enabled NO
```

Parameters (`TEST_RUNNER_` prefix is stripped by xcodebuild): `HARNESS_STEPS` (JSON array, for
`testRunSteps`), or for single segments `HARNESS_VALUE` (`a|b` = any of; trailing `*` = prefix),
`HARNESS_TEXT`, `HARNESS_ROLE`, `HARNESS_NAME`, `HARNESS_TIMEOUT`, `HARNESS_OPTIONAL`,
`HARNESS_SCREENSHOT`; always optional `HARNESS_RESULT_FILE` (JSON per-step results on the Mac) and
`HARNESS_DEFAULT_TIMEOUT` (15 s).

Segments: `acceptOpenURLDialog`, `activate`, `expectState`, `expectAuthState`, `expectLastError`,
`expectNoError`, `expectScreen`, `expectChatScreen`, `expectCallScreen`, `expectElement`,
`tapElement`, `closeSettings`, `sendChatMessage`, `expectMessage`, `expectAlert`,
`tapAlertButton`, `closeEngagementUI`, `endEngagementUI`, `submitSurvey`, `dismissSurvey`,
`sendSecureMessage`, `resetUI`, `screenshot`. The scenario vocabulary that maps onto them is in
`scenarios/README.md`.

## Rules the code follows

- Elements by accessibility identifier only; markers by `app.otherElements[<id>].value`.
- Every wait is a bounded poll of a live query (`waitForExistence` or a 0.2 s run-loop poll);
  no fixed sleeps.
- Never `launch()`. Before the first step of an invocation: tap the SpringBoard open-URL dialog if
  it is up, then `activate()` if the app is in the background. If the app is not running the step
  fails as `infra` (activating would launch it without the harness configuration).
- `continueAfterFailure = false`; the step result is written before `XCTFail`, so the runner knows
  which step failed and whether it was an assertion (`fail`) or the harness (`infra`).

## Proven on "Harness iPhone 17" (iOS 18.6, Xcode 26.3), 2026-12-08

- **Attaching across invocations works and the app is not terminated.** GliaTestApp launched once
  by `device-prepare` (pid 15508). Five separate `xcodebuild test-without-building` invocations:
  (1) `testTapElement` `main_settings_button`, (2) `testExpectScreen settings` → pass; pid 15508;
  (3) new invocation `testExpectScreen settings` → pass (the sheet opened by invocation 1 was still
  up), (4) `testTapElement screen_settings_barButtonItem_done`, (5) `testExpectScreen main` → pass;
  pid 15508; then a deliberately failing invocation (`testExpectScreen settings`, 2 s → exit 65)
  → pid still 15508. XCTest does not terminate an app it only attached to, also on failure; no
  configuration was needed.
- **Screenshots land on the Mac directly**: the runner process on the simulator writes the PNG to
  the absolute host path (`Data.write`). An XCTAttachment fallback exists but was never needed.
- **SpringBoard dialog**: on a freshly erased harness simulator the first `simctl openurl` showed
  `Open in “Glia Test”?`; the preamble's XCUITest prologue tapped `Open` (twice: one dialog per
  pending URL) and the ping deeplink's marker (`engagement_start_invalid_kind`) then appeared.
- **Overhead**: with `-xctestrun` (no project load), one `test-without-building` invocation costs
  2.7–3.3 s beyond the steps themselves (up to 8.5 s right after a rebuild). `-project/-scheme`
  instead of `-xctestrun` cost ~6.6 s. Hence `testRunSteps`: consecutive visitor steps between
  operator steps share one invocation.
- A failing invocation takes ~10–15 s longer (XCTest collects failure diagnostics) and its
  xcresult is ~60 MB; the runner deletes it (its own JSON + log say what failed).
