---
name: local-core
description: Switch GliaWidgets between a local checkout of the Core SDK (ios-sdk) and the released Core xcframework. Use when asked to build or test against local Core, use a Core branch, link or bind Core locally, switch back to the released or remote Core, or when Widgets does not see a change made in Core.
---

# Local or released Core SDK

GliaWidgets normally links the released GliaCoreSDK xcframework, pinned in
`WidgetsDependencies/Package.swift`. `scripts/local-core` switches it to a
local `ios-sdk` checkout built from sources, and back.

```bash
scripts/local-core status          # which Core is in use now
scripts/local-core enable [path]   # local checkout; path defaults to ../ios-sdk
scripts/local-core disable         # released xcframework
```

Start with `status`, and say which Core is in use before and after.

## Switching to the local checkout

1. Look at the checkout before linking it, and tell the engineer what you
   found, because that is the code Widgets will be built against:

   ```bash
   git -C ../ios-sdk status --short --branch
   ```

   Do not change its branch, pull, or edit files there. If it is on the wrong
   branch, say so and let the engineer switch it.
2. Run `scripts/local-core enable [path]`. If it reports that the checkout
   does not build as a Swift package, the checkout is too old; stop and report.
3. Clear what was built with the other Core (see below).
4. Build. A compile error inside Core sources is a fact about that Core
   branch, not something to fix from this repository.

## Switching back to the released Core

1. Run `scripts/local-core disable`.
2. Clear what was built with the other Core (see below).
3. Build and run the checks again.

## After every switch, in either direction

Stale build products make the result misleading: the build may still contain
the previous Core.

- Command line: remove the check build products, then run `scripts/check.sh`,
  which resolves packages again.

  ```bash
  rm -rf .build/check/DerivedData
  ```

- Xcode: File > Packages > Resolve Package Versions, then Product > Clean
  Build Folder. Ask the engineer to do this if Xcode is open.

## While the local Core is on

- `enable` writes `WidgetsDependencies/Package@swift-*.swift`. It is ignored
  by git and must stay uncommitted. Never add it with `git add -f`.
- Passing checks mean "works with this local Core", not "works with what
  customers get". Say which Core a result was produced with whenever you
  report one.
- Changes to Core itself belong in a separate pull request in the `ios-sdk`
  repository. Do not edit that checkout from here; describe the change that is
  needed instead.

## Before a commit or pull request

1. Switch back to the released Core and run the checks again.
2. If Widgets now fails because it needs Core code that is not released yet,
   report that plainly. Pull request CI builds against the released Core, so
   it will fail the same way until that Core version ships. Do not work around
   it by changing versions, URLs or checksums in the package manifests; the
   release workflows set those.
3. Leave the switch in the state the engineer had it in when you started,
   unless they asked for something else, and say which state that is.
