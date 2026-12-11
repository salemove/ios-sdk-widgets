#!/bin/sh
# Mock-based self-test of the operator CLI (npm test).
#
# Starts its OWN throwaway headless Chrome (free port, temp profile) and the
# mock hub, runs every command against them, then kills only that Chrome PID
# and deletes the temp profile. Never touches the owner's Chrome or
# ~/.glia-mobile-loop/.
#
# Proves: command logic, exit codes, timeouts, failure artifacts, env-file
# loading, disconnect-without-close. Does NOT prove the live GliaHub selectors.
#
#   LIVE_LOGIN=1 sh test/run.sh   also checks `check` -> not_logged_in against
#                                 the real https://app.beta.glia.com login page
#   KEEP_TEST_DIR=1               keep the temp dir (artifacts) for inspection
#   CHROME_BIN=...                Chrome binary (default: /Applications/Google Chrome.app)
set -u

DIR=$(cd "$(dirname "$0")/.." && pwd)
CHROME_BIN=${CHROME_BIN:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/glia-operator-test.XXXXXX")
RUN_DIR="$WORK/run"
CHROME_PID=""
MOCK_PID=""
PASS=0
FAIL=0

cleanup() {
  [ -n "$CHROME_PID" ] && kill "$CHROME_PID" 2>/dev/null && wait "$CHROME_PID" 2>/dev/null
  [ -n "$MOCK_PID" ] && kill "$MOCK_PID" 2>/dev/null && wait "$MOCK_PID" 2>/dev/null
  if [ "${KEEP_TEST_DIR:-0}" = 1 ]; then echo "kept: $WORK"; else rm -rf "$WORK"; fi
}
trap cleanup EXIT INT TERM

free_port() {
  node -e 'const s=require("net").createServer().listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})'
}

wait_http() { # url, tries (x0.2s)
  i=0
  while [ "$i" -lt "$2" ]; do
    curl -s -o /dev/null --max-time 1 "$1" && return 0
    i=$((i + 1)); sleep 0.2
  done
  return 1
}

CDP_PORT=$(free_port)
MOCK_PORT=$(free_port)
CLOSED_PORT=$(free_port) # listener closed again right away: nothing answers there
CDP="http://127.0.0.1:$CDP_PORT"
MOCK="http://127.0.0.1:$MOCK_PORT"

"$CHROME_BIN" --headless=new --remote-debugging-port="$CDP_PORT" --user-data-dir="$WORK/profile" \
  --no-first-run --no-default-browser-check about:blank >"$WORK/chrome.log" 2>&1 &
CHROME_PID=$!
node "$DIR/test/mock-server.mjs" "$MOCK_PORT" >"$WORK/mock.log" 2>&1 &
MOCK_PID=$!
wait_http "$CDP/json/version" 75 || { echo "FAIL: throwaway Chrome did not start"; exit 1; }
wait_http "$MOCK/__state" 50 || { echo "FAIL: mock server did not start"; exit 1; }
echo "throwaway Chrome pid=$CHROME_PID cdp=127.0.0.1:$CDP_PORT mock=127.0.0.1:$MOCK_PORT"

OUT="$WORK/out.txt"
: >"$WORK/env-empty"
# Playwright creates playwright-artifacts-* under TMPDIR; keep the CLI's and the helpers' apart
mkdir -p "$WORK/tmp-cli" "$WORK/tmp-helpers"
export TMPDIR="$WORK/tmp-cli"

op() { # operator CLI against the throwaway Chrome + mock hub
  GLIA_HARNESS_CDP_URL="$CDP" GLIA_HARNESS_HUB_URL="$MOCK/" GLIA_HARNESS_ENV_FILE="$WORK/env-empty" \
    "$DIR/operator" "$@" --run-dir "$RUN_DIR"
}
control() { TMPDIR="$WORK/tmp-helpers" node "$DIR/test/control.mjs" "$CDP" "$MOCK" "$1"; }

# expect <name> <exit> <pattern> -- <command...>
expect() {
  name=$1; want=$2; pattern=$3; shift 4
  "$@" >"$OUT" 2>&1
  got=$?
  if [ "$got" = "$want" ] && grep -Eq -- "$pattern" "$OUT"; then
    PASS=$((PASS + 1)); echo "PASS $name (exit $got)"
  else
    FAIL=$((FAIL + 1)); echo "FAIL $name (exit $got, want $want, pattern '$pattern')"; sed 's/^/     /' "$OUT"
  fi
}
check_true() { # name, then a shell test
  name=$1; shift
  if "$@"; then PASS=$((PASS + 1)); echo "PASS $name"; else FAIL=$((FAIL + 1)); echo "FAIL $name"; fi
}
artifacts_exist() { # DOM= and SCREENSHOT= paths in $OUT point to non-empty files
  dom=$(sed -n 's/^DOM=//p' "$OUT"); png=$(sed -n 's/^SCREENSHOT=//p' "$OUT")
  [ -n "$dom" ] && [ -s "$dom" ] && [ -n "$png" ] && [ -s "$png" ]
}
ops_contain() { control ops | grep -q -- "$1"; }

# 1. Chrome unreachable
expect "check: chrome unreachable" 10 '^STATE=chrome_unreachable ' -- \
  env GLIA_HARNESS_CDP_URL="http://127.0.0.1:$CLOSED_PORT" GLIA_HARNESS_ENV_FILE="$WORK/env-empty" "$DIR/operator" check

# 2. Not logged in (CLI opens the hub tab itself: none exists yet)
control '{"reset":true,"loggedIn":false}'
node "$DIR/test/tabs.mjs" "$CDP" >"$WORK/tabs-before.txt"
expect "check: not logged in (mock /login)" 11 '^STATE=not_logged_in ' -- op check

# 3. Config from env file; only the CDP host:port may be printed
printf 'GLIA_HARNESS_SITE_ID=SECRET-SITE-123\nGLIA_HARNESS_CDP_URL=%s   # comment\nGLIA_HARNESS_HUB_URL="%s/"\n' "$CDP" "$MOCK" >"$WORK/env-file"
expect "check: config loaded from env file" 11 '^STATE=not_logged_in ' -- \
  env -u GLIA_HARNESS_CDP_URL -u GLIA_HARNESS_HUB_URL GLIA_HARNESS_ENV_FILE="$WORK/env-file" "$DIR/operator" check
check_true "env file values not printed" sh -c "! grep -q SECRET-SITE-123 '$OUT'"

# 4-6. Logged in: unavailable / ready, and availability switching
control '{"loggedIn":true,"available":false}'
expect "check: unavailable" 12 '^STATE=unavailable ' -- op check
expect "set-available" 0 '^RESULT=ok CMD=set-available .*STATE=available' -- op set-available
expect "check: ready" 0 '^STATE=ready RESULT=ok' -- op check
expect "set-unavailable" 0 'RESULT=ok CMD=set-unavailable' -- op set-unavailable
expect "check: unavailable again" 12 '^STATE=unavailable ' -- op check
# Live GliaHub shows "unavailable" while a request rings, so accept only refuses
# when the operator is unavailable AND nothing is ringing.
expect "accept while unavailable, nothing ringing -> refused" 12 '^RESULT=unavailable CMD=accept' -- op accept --timeout 5
control '{"incoming":null}'
expect "set-available (again)" 0 'RESULT=ok CMD=set-available' -- op set-available

# 7. Accept with nothing incoming -> assertion failure + artifacts
expect "accept: no request -> assertion failed" 3 '^RESULT=assertion_failed CMD=accept' -- op accept --timeout 2
check_true "accept failure saved DOM + screenshot" artifacts_exist

# 8-12. Chat happy path
control '{"incoming":"chat"}'
expect "accept chat" 0 '^RESULT=ok CMD=accept' -- op accept --timeout 10
check_true "mock saw accept" ops_contain '"action":"accept"'
expect "send" 0 '^RESULT=ok CMD=send' -- op send "operator says hi 4711"
check_true "mock received sent text" ops_contain 'operator says hi 4711'
control '{"visitorSay":"visitor says hello 4711"}'
expect "expect-message" 0 '^RESULT=ok CMD=expect-message' -- op expect-message "visitor says hello 4711"
expect "expect-message: absent -> assertion failed" 3 '^RESULT=assertion_failed CMD=expect-message' -- \
  op expect-message "never sent text" --timeout 2
expect "end (with confirm dialog)" 0 '^RESULT=ok CMD=end' -- op end
check_true "mock saw end" ops_contain '"action":"end"'

# 13. Selector failure: no composer after end -> exit 4 + artifacts
expect "send after end -> selector failed" 4 '^RESULT=selector_failed CMD=send .*SELECTOR=chatComposer' -- \
  op send "too late" --timeout 2
check_true "selector failure saved DOM + screenshot" artifacts_exist

# 14. Media accept (mock) and visitor-ended engagement
control '{"incoming":"video"}'
expect "accept --media audio on a video request -> assertion failed" 3 'RESULT=assertion_failed CMD=accept' -- \
  op accept --media audio --timeout 5
expect "accept --media video" 0 '^RESULT=ok CMD=accept .*MEDIA=video' -- op accept --media video --timeout 10
control '{"visitorEnd":true}'
expect "expect-engagement-ended" 0 '^RESULT=ok CMD=expect-engagement-ended' -- op expect-engagement-ended --timeout 5

# 15. Broken UI: logged in but availability control missing -> check exit 4 + artifacts
control '{"broken":true}'
expect "check: UI broken -> selector failed" 4 '^STATE=unknown RESULT=selector_failed .*SELECTOR=availabilityIs' -- op check --timeout 3
check_true "check selector failure saved DOM + screenshot" artifacts_exist
control '{"broken":false}'

# 16. screenshot / inspect / usage
expect "screenshot" 0 '^RESULT=ok CMD=screenshot' -- op screenshot mock-ready
check_true "screenshot file exists" test -s "$RUN_DIR/operator/mock-ready.png"
expect "inspect" 0 '^RESULT=ok CMD=inspect' -- op inspect --timeout 5
check_true "inspect dump lists the availability switch" sh -c "grep -q '\"ariaLabel\": \"Availability\"' '$RUN_DIR'/operator/inspect-*.json"
expect "unknown command -> usage" 2 'RESULT=usage' -- op frobnicate

# 17. Disconnect, not close: Chrome alive, owner's tab and hub tab still open
check_true "throwaway Chrome still running" kill -0 "$CHROME_PID"
node "$DIR/test/tabs.mjs" "$CDP" >"$WORK/tabs-after.txt"
check_true "pre-existing about:blank tab still open" grep -qx 'about:blank' "$WORK/tabs-after.txt"
check_true "hub tab opened by the CLI still open" grep -q "^$MOCK/" "$WORK/tabs-after.txt"
check_true "no extra tabs left behind" test "$(grep -c . "$WORK/tabs-after.txt")" = "$(($(grep -c . "$WORK/tabs-before.txt") + 1))"
check_true "CLI left no Playwright temp dirs" test -z "$(ls -A "$WORK/tmp-cli")"

# 18. Optional: real beta login page
if [ "${LIVE_LOGIN:-0}" = 1 ]; then
  expect "LIVE: check against app.beta.glia.com -> not_logged_in" 11 '^STATE=not_logged_in .*app\.beta\.glia\.com/login' -- \
    env -u GLIA_HARNESS_HUB_URL GLIA_HARNESS_CDP_URL="$CDP" GLIA_HARNESS_ENV_FILE="$WORK/env-empty" "$DIR/operator" check --run-dir "$RUN_DIR"
fi

echo "passed=$PASS failed=$FAIL"
[ "$FAIL" = 0 ]
