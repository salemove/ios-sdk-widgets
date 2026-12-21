# Gates on iOS

The order, the exit codes and the triage rules are in `SK/references/gates.md`; this file holds what
is true only for iOS. `WT`/`CWT` = the SDK and Core worktrees (`SK/scripts/repos T`).

## Full unit tests

`SK/scripts/unit-test WT --run T` runs GliaWidgetsTests + TestingAppTests. Add
`--scheme GliaTestAppTests` when that scheme exists
(`ls WT/GliaWidgets.xcodeproj/xcshareddata/xcschemes`) and GliaTestApp code changed.
Test ids look like `Target/Class/testFoo()`; pass them to `--only` without the parentheses.

Known order-dependent test (`APP-HOOKS.md` §4 in this folder):
`SecureConversationsTranscriptModelTests.testStartLoadsConfigurationAndChatHistoryAndGetUnreadMessageCount`.
It still goes through the triage; knowing it does not make it green.

Never change schemes, test plans or `.swiftlint.yml`.

## "Unreleased core" signature

The SDK base branch uses core API that the released xcframework (pinned in `WidgetsDependencies`)
lacks. Signature in `build` output / log:

- `value of type 'GliaCore…' has no member '…ForWidgets'` (seen: `fileUploadAvailabilityStreamForWidgets`
  in `CoreSDKClient.Live.swift`), or other "has no member" / "cannot find … in scope" errors in
  `GliaWidgets/Sources/CoreSDKClient/` that name core types.

## Base comparison

The base worktree shares the ticket's derived data (no extra 2.5 GB) because the scripts infer the
ticket from the path, so rebuild the ticket afterwards (the last command of the block in the shared file).

## Core unit tests (no harness script yet)

`scripts/unit-test` only drives the SDK workspace. Until a core gate script exists:
- Derive the command from `CWT/GliaCoreSDK/fastlane/Fastfile` (the `scan` lane, scheme `GliaCoreSDK`)
  as a plain `xcodebuild test` on the harness simulator (UDID in `RUN/simulator-udid`, else
  `xcrun simctl list devices | grep "Harness iPhone 17"`), with `-derivedDataPath ~/.glia-mobile-loop/dd/T-core`
  (+~2 GB: check disk) and `-parallel-testing-enabled NO` (MediaManager suites crash on a known,
  pre-existing GliaTelemetry race when run in parallel). Log to `RUN/logs/core-unit-test-<time>.log`.
- If the core workspace needs a `Pods/` folder the worktree lacks, or the command is unclear: STOP and
  ask the owner once; record the confirmed command in `state.md` and reuse it.
- Exit 0 → pass. Exit 65 or compile errors in the log → gate failed. Anything else → infrastructure.
- Quote the exact command in the PR.
- `worktree-remove` does not delete `~/.glia-mobile-loop/dd/T-core`; tell the owner at the end (`rm -rf` it by hand).

## Commit hooks

`.git-hooks`: secret scan, SwiftLint when enabled. Do not set `SHOULD_PREPARE_COMMIT_MSG` (the hook
would append the ticket line again).
