---
name: verify
description: Check that a change to GliaWidgets really works, beyond compiling. Use before committing code changes, before opening a pull request, and when asked to verify, test or prove a change.
---

# Verify a change

Pick the steps by what the change touches. Report each step you ran with its
result, and each step you skipped with the reason. A step that cannot run (no
simulator, no reference images) is reported as not run, never as passed.

## 1. Every code change: the fast checks

```bash
scripts/check.sh
```

SwiftLint, then the build and unit tests of `GliaWidgetsTests`. About two
minutes once packages are downloaded. Logs are in `.build/check/logs/`.

To run one test while iterating, after `scripts/check.sh` has built once:

```bash
xcodebuild test-without-building \
  -workspace GliaWidgets.xcworkspace -scheme GliaWidgetsTests \
  -destination "platform=iOS Simulator,id=<simulator id>" \
  -clonedSourcePackagesDirPath .build/check/spm \
  -derivedDataPath .build/check/DerivedData \
  -skipPackageUpdates -enableCodeCoverage NO \
  -only-testing:GliaWidgetsTests/<TestClass>/<testMethod>
```

`xcrun simctl list devices available` shows the simulator ids. After editing
sources, run `scripts/check.sh` again so the build is current.

## 2. A change to anything a user sees: the snapshot tests

The reference images live in a separate repository, checked out at
`SnapshotTests/__Snapshots__`, and were recorded on iPhone 16 with iOS 18.6.
Other simulators give false differences.

First check both exist. If the folder is missing or that simulator is not
installed, stop and say so.

```bash
for action in build-for-testing test-without-building; do
  xcodebuild "$action" \
    -workspace GliaWidgets.xcworkspace -scheme SnapshotTests \
    -destination "platform=iOS Simulator,id=<iPhone 16, iOS 18.6 id>" \
    -clonedSourcePackagesDirPath .build/check/spm \
    -derivedDataPath .build/check/DerivedData \
    -skipPackageUpdates -enableCodeCoverage NO
done
```

Do not record new reference images, and do not commit or push in
`SnapshotTests/__Snapshots__`. Re-recording belongs to the engineer, because a
recorded image becomes the truth every later run is compared with. List the
tests that differ and say whether the change explains each difference.

## 3. A change to project settings, packages or the test app: the device build

```bash
xcodebuild build \
  -workspace GliaWidgets.xcworkspace -scheme GliaTestApp \
  -configuration Release -destination 'generic/platform=iOS' \
  -clonedSourcePackagesDirPath .build/check/spm \
  -derivedDataPath .build/check/DerivedData \
  -skipPackageUpdates CODE_SIGNING_ALLOWED=NO
```

## 4. A change in behaviour: run it

Build and launch `GliaTestApp` (bundle id `com.glia.GliaTestApp`) in the
simulator, walk through the flow that changed, and take a screenshot of the
result. The `test-app` skill does this, including flows that need the Glia Hub
as operator. Use the legacy `TestingApp` only when the flow does not exist in
GliaTestApp, and say so.

Some engineers keep a scenario harness in an untracked folder under
`.claude/skills/`. If one is present, read its own documentation and use it for
end-to-end scenarios instead of driving the app by hand. Do not edit the
harness or add files to its folder.

## 5. A change that touches public API: review it against the base branch

Customers compile against every `public` and `open` symbol, wherever it is
declared, so a change here can break their build. List the lines that add,
remove or alter one (the base is usually `development`):

```bash
git diff origin/development -- GliaWidgets | grep -E '^[+-].*\b(public|open)\b'
```

The grep only finds lines carrying the keyword. Also read the diff for changes
inside public types that it misses: members of a public protocol or enum,
default argument values, and anything in a `public extension`.

Report, for each symbol:

- Removed, renamed, or changed in signature, type or default value: breaking.
  Unless the ticket asks for the break, restore the old symbol and deprecate it
  with `@available(*, deprecated, message:)` and a migration hint.
- A new case in a public enum or a new requirement in a public protocol:
  breaking for customers who switch over it or conform to it. Say so.
- Added: needs `///` documentation, since the published reference is generated
  from it. Check that it has to be public at all.

If nothing public changed, say that in one line.

## What this skill does not cover

Pull request CI runs steps 1 to 3 again on a clean machine. Passing here does
not replace it.
