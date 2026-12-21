#!/usr/bin/env bash
# Authenticates GliaTestApp on a simulator with GLIA_JWT, through the app's JWT alert, so no agent handles the token.
# It prints only status lines. It never prints the token, a field value or the screen tree.
# Start on the main screen with the SDK configured. AXe types with the simulator's hardware keyboard layout, and a
# wrong layout turns "-" into "+". So it first types a harmless probe into the empty Access Token field and checks it.
# Usage: authenticate.sh [--layout <name>] <simulator-udid>    --layout skips the probe, for example --layout Estonian
# Exits 0 when the app is authenticated, 1 on a failure, 2 on wrong usage.
set -u

here=$(cd "$(dirname "$0")" && pwd)
ui=$here/ui.py
cd "$(git -C "$here" rev-parse --show-toplevel)" || exit 1

layout=
if [ "${1:-}" = --layout ]; then layout=${2:-}; shift 2 || exit 2; fi
[ $# -eq 1 ] && [ -n "$1" ] || { sed -n 's/^# Usage: /Usage: /p' "$here/authenticate.sh" >&2; exit 2; }
udid=$1

# A key in local.env wins, even with an empty value. The environment counts only when the key is not there.
jwt() {
  if [ -f local.env ] && grep -q "^GLIA_JWT=" local.env; then
    sed -n 's/^GLIA_JWT=//p' local.env | head -n 1 | tr -d '\r\n'
  else
    printenv GLIA_JWT | tr -d '\r\n'
  fi
}

jwt | grep -q . || { echo "failed: GLIA_JWT is empty or unset. Ask the user to add it to local.env or the environment."; exit 1; }

# Only these two reads touch the tree. They print yes or no, or a point.
has() { axe describe-ui --udid "$udid" 2>/dev/null | python3 -I "$ui" - --has "$1" 2>/dev/null; }
point() { axe describe-ui --udid "$udid" 2>/dev/null | python3 -I "$ui" - "$1" 2>/dev/null; }

wait_for() { # text yes|no seconds
  local end=$((SECONDS + $3))
  until [ "$(has "$1")" = "$2" ]; do
    [ "$SECONDS" -ge "$end" ] && return 1
    sleep 0.5
  done
}

tap_point() { axe tap -x "${1% *}" -y "${1#* }" --udid "$udid" >/dev/null 2>&1; }

alert="Add JWT authentication token"

open_alert() {
  axe tap --id main_toggle_authenticate_button --udid "$udid" >/dev/null 2>&1
  wait_for "$alert" yes 5 || { echo "failed: the JWT alert did not open"; exit 1; }
}

# Cancel clears both fields (ContentView.swift). A tap while the keyboard moves in can get lost, so it tries 3 times.
cancel_alert() {
  local try
  for try in 1 2 3; do
    tap_point "$cancel"
    wait_for "$alert" no 2 && return
  done
  echo "failed: the JWT alert did not close"
  exit 1
}

# Waits for the keyboard, so the first keys are not lost.
focus() { # placeholder
  axe tap --value "$1" --element-type TextField --udid "$udid" >/dev/null 2>&1
  sleep 1
}

if [ "$(has Deauthenticate)" = yes ]; then echo "already authenticated"; exit 0; fi
if [ "$(has main_toggle_authenticate_button)" != yes ] || [ "$(has Authenticate)" != yes ]; then
  echo "failed: not on the main screen with Authenticate. Configure first and close any alert or screen."
  exit 1
fi

# The fields are still empty, so a point read is safe. The buttons show up twice in the tree, so --id fails on them.
open_alert
create=$(point create_authentication_alert_button)
cancel=$(point cancel_authentication_alert_button)
if [ -z "$create" ] || [ -z "$cancel" ]; then
  echo "failed: the alert buttons were not found"
  [ -n "$cancel" ] && cancel_alert
  exit 1
fi

# Candidates: auto, the simulator's keyboard languages by English name (et_EE is Estonian), then us.
candidates() {
  echo auto
  local codes plist=~/Library/Developer/CoreSimulator/Devices/$udid/data/Library/Preferences/.GlobalPreferences.plist
  codes=$({ xcrun simctl spawn "$udid" defaults read -g ApplePasscodeKeyboards 2>/dev/null ||
    plutil -extract ApplePasscodeKeyboards json -o - "$plist" 2>/dev/null; } |
    tr ',' '\n' | tr -d ' "()[]' | grep -v '^emoji$' | sed 's/[_-].*//' | grep . | awk '!seen[$0]++')
  # shellcheck disable=SC2086
  [ -n "$codes" ] && osascript -l JavaScript - $codes <<'JS' 2>/dev/null
ObjC.import("Foundation")
function run(codes) {
  const english = $.NSLocale.alloc.initWithLocaleIdentifier("en")
  return codes.map(code => ObjC.unwrap(english.localizedStringForLanguageCode(code))).filter(Boolean).join("\n")
}
JS
  echo us
}

probe=probe-x_y.Z9
if [ -z "$layout" ]; then
  tried=()
  # The list comes on fd 3, so the axe commands in the loop cannot read it from standard input.
  while IFS= read -r candidate <&3; do
    [ -n "$candidate" ] || continue
    case " ${tried[*]-} " in *" $candidate "*) continue ;; esac
    tried+=("$candidate")
    [ ${#tried[@]} -gt 1 ] && open_alert
    focus 'Access Token (Optional)'
    if printf %s "$probe" | axe type --stdin --layout "$candidate" --udid "$udid" >/dev/null 2>&1 &&
      sleep 1 && [ "$(has "$probe")" = yes ]; then
      layout=$candidate
    fi
    cancel_alert
    [ -n "$layout" ] && break
  done 3< <(candidates)
  if [ -z "$layout" ]; then
    echo "failed: no keyboard layout typed the probe exactly. Tried: ${tried[*]-}"
    exit 1
  fi
  open_alert
fi
echo "layout: $layout"

focus 'JWT Token'
jwt | axe type --stdin --layout "$layout" --udid "$udid" >/dev/null 2>&1 || {
  echo "failed: axe type did not accept the layout"
  cancel_alert
  exit 1
}
# axe type returns before the keys arrive, at about 6 ms a character.
sleep "$(($(jwt | wc -c) * 6 / 1000 + 2))"
tap_point "$create"

# The alert must be gone before any other read, because its field still holds the token.
if ! wait_for "Create Authentication" no 5; then
  tap_point "$cancel"
  echo "failed: the alert stayed open after Create. It was cancelled."
  exit 1
fi

end=$((SECONDS + 15))
while [ "$SECONDS" -lt "$end" ]; do
  if [ "$(has Deauthenticate)" = yes ]; then echo authenticated; exit 0; fi
  if [ "$(has 'Authentication Failed')" = yes ]; then
    echo "failed: the app shows Authentication Failed. Check that the JWT belongs to this site. Dismiss with OK."
    exit 1
  fi
  sleep 1
done
echo "failed: no Deauthenticate label after 15 s"
exit 1
