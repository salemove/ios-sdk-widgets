# GliaWidgets SDK

The UI layer of Glia's iOS SDK: chat, audio and video calls, secure
conversations. Customers compile it into their own apps, on top of GliaCoreSDK.

This repository is public. Keep internal hostnames, environment names, site
ids and queue ids out of every committed file, including tests and comments.

First time here? Run `/setup` for the GitHub, Jira, Confluence and simulator
integrations.

## Commands

```bash
scripts/check.sh                          # lint, build, unit tests (about two minutes)
swiftlint lint --config .swiftlint.yml    # lint only
```

Run `scripts/check.sh` before saying a change is done. It mirrors pull request
CI, which uses Xcode 26.3 and the iPhone 16 simulator on iOS 18.6.

A hook runs it for you when you `git commit` code changes and blocks the commit
if it fails, so a commit can take a couple of minutes. Fix the failure instead
of looking for a way around the hook.

One test, after `scripts/check.sh` has built once:

```bash
xcodebuild test-without-building \
  -workspace GliaWidgets.xcworkspace -scheme GliaWidgetsTests \
  -destination "platform=iOS Simulator,id=<simulator id>" \
  -clonedSourcePackagesDirPath .build/check/spm \
  -derivedDataPath .build/check/DerivedData \
  -skipPackageUpdates -enableCodeCoverage NO \
  -only-testing:GliaWidgetsTests/<TestClass>/<testMethod>
```

Snapshot tests, the device build and running the app are in the `verify` skill.

## Tools

- Jira: the `acli` CLI (`acli jira workitem view MOB-1234`), not the Atlassian
  MCP server. The CLI returns far less text per ticket.
- Confluence: the Atlassian MCP server, which reads page content better.
- GitHub: the `gh` CLI.
- Simulator: the `test-app` skill builds, launches and tests `GliaTestApp`
  (`com.glia.GliaTestApp`) with AXe, and falls back to mobile-mcp. The legacy
  `TestingApp` is only for changes to `TestingApp/` itself or flows GliaTestApp
  lacks; say so when you fall back.

## Platform Services

> Read by Glia's engineering knowledge base and review bots. Update it when a
> dependency is added or removed.

This SDK reaches no Glia backend service directly — all networking, auth and
data flow through the Core SDK. The Glia libraries it embeds:

| Library | Role |
|---------|------|
| `ios-sdk` | GliaCoreSDK — the only layer that talks to the platform |
| `phoenix-channels-kmm-bundle` | XCFramework wrapping the shared KMM Phoenix Channels client |

## Dependencies and the local Core SDK

Dependencies come through Swift Package Manager only. The project links the
`GliaCore` product of the local `WidgetsDependencies` package, which pins the
released xcframeworks.

GliaCoreSDK lives in a separate private repository, `ios-sdk`. Do not edit it
from here. To build against a local checkout of it:

```bash
scripts/local-core enable [path]   # path defaults to ../ios-sdk
scripts/local-core status
scripts/local-core disable         # back to the released xcframework
```

`enable` writes `WidgetsDependencies/Package@swift-*.swift`, which is ignored
and stays uncommitted: with it, a build no longer tests what customers get.
After switching, resolve packages again and clean the build folder.

Versions, binary target URLs and checksums in `Package.swift`,
`WidgetsDependencies/Package.swift`, the Xcode project and
`GliaWidgets/StaticValues.swift` are set by the release workflows. Change them
only when that is the task.

## Worktrees

- A worktree of this repo goes to `../worktrees/<task>/ios-sdk-widgets`,
  counted from the main checkout: `<task>` is the ticket id in lower case
  (`mob-1234`) or a short task name. A hook blocks `git worktree add` to any
  other path. When the task also needs ios-sdk, its worktree goes in the same
  `<task>` folder, so that `scripts/local-core enable` here finds this ticket's
  Core at `../ios-sdk` and not the main checkout.
- New work starts from `development`. Fetch it, then name the branch and the
  base: `git fetch origin development`, then
  `git worktree add <path> -b MOB-1234-short-name origin/development`. The hook
  blocks a new branch from any other base, and the bare form, where git names
  the branch `ios-sdk-widgets` and starts from whatever is checked out here. To
  continue a branch that exists, name it after the path without `-b`. A branch
  from another base, such as a hotfix from a release branch, is the engineer's
  to create.
- Never in a temp folder and never next to the main checkout: those were
  mistaken for clones and left behind.
- Do not remove a worktree that has uncommitted changes. Say what is in it and
  let the engineer decide; `git worktree remove --force` is denied.

## Snapshot tests

Reference images are in a separate repository (`ios-widgets-snapshots`, Git
LFS), checked out at `SnapshotTests/__Snapshots__` and ignored here. They were
recorded on iPhone 16, iOS 18.6; other simulators give false differences.

Re-recording, committing and pushing reference images is the engineer's job,
because a recorded image becomes the truth later runs are compared with. When a
UI change makes snapshots differ, list the tests and leave the images alone.

## Public API

Everything under `GliaWidgets/Public` is compiled against by customers. Do not
remove, rename or change the signature of a public symbol without a ticket
that asks for it; deprecate with `@available(*, deprecated, message:)` and a
migration hint instead. New `public` and `open` symbols get `///`
documentation, since the published reference is generated from it.

## Security and logging

These are not checked by a linter.

- Widgets does no networking and stores no credentials, tokens or personal
  data. Both go through GliaCoreSDK, where they are audited once.
  `UserDefaults` is for non-sensitive UI preferences only.
- Log through the Core SDK logger from the component's `Environment`, not
  `print()`, so customers control what is emitted.
- Log UI events, navigation and errors. Do not log visitor input, operator
  names or message content: logs leave the device.
- Secure conversations hide sensitive content when the app goes to the
  background or the screen is recorded. Keep that behaviour when touching those
  screens.

## Conventions the code does not show at a glance

- Colors, fonts and other styling come from `Theme`, never literals. Customers
  restyle the SDK through it and through remote configuration.
- User-facing strings come from the generated `Localization` (swiftgen, from
  `GliaWidgets/Resources/en.lproj/Localizable.strings`).
- Dependencies are injected through each type's `Environment` struct, which is
  what makes them replaceable in tests. No new singletons.
- Navigation goes through the coordinators.
- Combine for new reactive code. ReactiveSwift is only for Core SDK interop and
  is being phased out.
- Every custom control needs accessibility labels and traits, dynamic type,
  dark mode and safe-area support. Do not rename accessibility identifiers:
  customers' UI tests use them.
- Tests use expectations or mock schedulers, not `sleep()`. A flaky test gets
  fixed or reported, not disabled.
- Comments explain why, not what.
