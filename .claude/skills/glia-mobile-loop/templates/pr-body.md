<!--
Harness section of the PR body (references/pr.md, section 4). Build runs/<T>/pr-body-<repo>.md as:
  1. the repo's own .github/PULL_REQUEST_TEMPLATE.md, filled in (Jira link, "What was solved?", true
     checkboxes only), with its Screenshots section replaced by the "Screenshots" block below;
  2. then everything below the line.
Keep only the [bracketed] variants that apply and delete the rest. iOS <version>: the `-- iOS … --`
section of `xcrun simctl list devices` that lists "Harness iPhone 17" (the harness uses the latest
installed runtime, so read it, do not assume it). Paths are relative to the skill
folder (never a home directory). No env values, tokens, site or queue ids.
-->

### Verification (glia-mobile-loop harness)

**Harness verdict: PASS** — attempt <n> of 5.
[**Harness verdict: FLAKY** — `<scenario>` passed only on retry (first try failed at step <s>: `<step>`). Not a clean pass.]
[Unit-test gate FLAKY: `<Target/Class/test>` failed in the full run and passed when rerun.]

Simulator iPhone 17, iOS <version> · beta, dedicated harness site · core: [released <version>] [local ios-sdk `<branch>` @ `<sha>`]
[Depends on: <core PR URL> — merge core first.]
[Widgets counterpart: <widgets PR URL>]
[Bug reproduced on the unfixed code: `<scenario>` failed at step <s> (`<step>`); it passes after the fix.]
[Not reproduced on simulator; verified by unit test and code analysis.]

#### Acceptance criteria (approved by the owner before coding)

```
<criteria.approved.md, verbatim>
```

| # | Tag | Verified by | Result | Evidence |
|---|-----|-------------|--------|----------|
| 1 | sim | `chat-basic` step 6 | PASS | `06-visitor-…png`, verifier: confirmed |
| 2 | sim | `<scenario>` step <s> | FLAKY | verifier: not visible in screenshots (assertion only) |
| 3 | unit | `GliaWidgetsTests/FooTests/testBar` | PASS | |
| 4 | manual | not verified by the harness | — | needs a person |

#### Scenario results

<per scenario: name, verdict, then the result.md table of the try that passed>

#### Gates

| Gate | Result | Detail |
|------|--------|--------|
| Build (GliaTestApp[, local core]) | PASS | |
| Unit tests (GliaWidgetsTests, TestingAppTests[, GliaTestAppTests]) | PASS | <passed>/<total> |
| [Core unit tests] | PASS | `<exact command>` |
| Lint (changed files strict + GliaWidgets module) | PASS | |
| Snapshot tests (report only, not blocking) | <passed>/<total> | [failing: … · references need updating in ios-widgets-snapshots (owner)] [not run: <reason>] |
| [Pre-existing failure accepted by owner] | — | `<test>`: fails on the base commit too |

#### Not covered

- <the "Not covered" line of the criteria>
- <[manual] criteria>
- <[sim] criteria the verifier marked NOT VISIBLE: asserted by the script, not visible in screenshots>
- Real camera/microphone media (simulator).

#### Screenshots

<!-- OWNER: drag these images here before marking the PR ready. -->
<!-- 1: runs/<T>/attempt-<n>/scenario/<name>/attempt-<k>/screenshots/<file>.png — criterion 1 -->
<!-- 2: … -->
_Screenshots to be added by the owner (local evidence from the harness run)._
