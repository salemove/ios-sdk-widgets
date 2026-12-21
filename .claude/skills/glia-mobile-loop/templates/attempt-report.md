# MOB-XXXX — attempt <n> of 5: FAILED

<!-- Template for runs/MOB-XXXX/attempt-<n>/report.md. Facts first, then the hypothesis. Paths
     relative to the skill folder. No secrets, no copied operator DOM. -->

Date: <ISO time>
Verdict source: <gate exit code | scenario exit code + step | verifier row>

## What failed
| Stage | Item | Exit / verdict | Where |
|-------|------|----------------|-------|
| diff-review | <file:line> — <rule> | – | runs/MOB-XXXX/attempt-<n>/diff-review.md |
| unit-test | <test id> | 1 | runs/MOB-XXXX/logs/unit-test-<target>-<time>.log |
| scenario | chat-basic step 6 `expect: …` | 1 | runs/MOB-XXXX/attempt-<n>/scenario/chat-basic/summary.md |
| verifier | criterion 2 CONTRADICTED | — | runs/MOB-XXXX/attempt-<n>/verifier.md |

## Evidence
- Failing step row (from result.md): `<row>`
- Screenshot(s): `<path>` — <what it shows, one line>
- Logs: `<path>` — <the first real error line, quoted>
- Video (failure only): `<path>`
- Operator artifacts (local only, never in a PR): `<path>`

## Root-cause hypothesis
<2–5 sentences. Cite file:line. Say how sure you are and what observation would confirm or refute it.>

## Proposed fix (input for attempt <n+1>)
1. <concrete change, file named>
2. <test to add or adjust — never to weaken>

## Compared with the previous attempt
<what changed since attempt n-1 and why it was not enough; "first attempt" otherwise>

## Environment events (did not count as failures)
<exit 3/4, operator 10–13, retries; "none">
