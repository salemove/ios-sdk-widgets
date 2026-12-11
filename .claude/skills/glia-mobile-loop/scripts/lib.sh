# shellcheck shell=bash disable=SC2034
# Shared helpers for the glia-mobile-loop harness scripts. Source it, do not run it.
#
# Exit codes used by every script:
#   0  success (gate passed / action done)
#   1  gate failed (compile error, failing test, lint violation, missing variable,
#      unsafe removal refused)
#   2  usage error
#   3  precondition missing (worktree, tool, simulator runtime, built app, env file)
#   4  infrastructure failure not caused by the code (package resolution, simulator
#      boot, xcodebuild crashed without a compiler error, network)
#
# Secrets: values from the env file are never printed. Only variable NAMES appear
# in output and logs.

set -uo pipefail

HARNESS_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HARNESS_SKILL_DIR="$(dirname "$HARNESS_SCRIPTS_DIR")"
HARNESS_HOME="${GLIA_HARNESS_HOME:-$HOME/.glia-mobile-loop}"
HARNESS_ENV_FILE="${GLIA_HARNESS_ENV_FILE:-$HARNESS_HOME/env}"
HARNESS_WORKTREES="$HARNESS_HOME/worktrees"
HARNESS_DD_ROOT="$HARNESS_HOME/dd"

# Owner's decision (2026-12-10): latest installed iOS, not the CI runtime (18.6).
HARNESS_SIM_NAME="Harness iPhone 17"
HARNESS_SIM_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-17"

TEST_APP_SCHEME="GliaTestApp"
TEST_APP_BUNDLE_ID="com.glia.GliaTestApp"

HARNESS_BASE_VARS=(GLIA_HARNESS_ENV GLIA_HARNESS_SITE_ID GLIA_HARNESS_QUEUE_ID GLIA_HARNESS_CDP_URL)

SCRIPT_NAME="$(basename "${0}")"

say()  { printf '%s: %s\n' "$SCRIPT_NAME" "$*"; }
warn() { printf '%s: warning: %s\n' "$SCRIPT_NAME" "$*" >&2; }
die()  { local code="$1"; shift; printf '%s: error: %s\n' "$SCRIPT_NAME" "$*" >&2; exit "$code"; }

now_stamp() { date +%Y%m%d-%H%M%S; }

# ---------------------------------------------------------------------------
# Environment file
# ---------------------------------------------------------------------------

# Reads KEY=VALUE lines for GLIA_HARNESS_* keys without evaluating them as shell.
# Accepts an optional `export ` prefix, surrounding quotes and trailing ` # comment`.
# A variable already set (non-empty) in the process environment wins over the file.
load_env() {
  if [[ ! -f "$HARNESS_ENV_FILE" ]]; then
    die 3 "env file not found (set GLIA_HARNESS_ENV_FILE or create ~/.glia-mobile-loop/env from env.example)"
  fi
  if [[ ! -r "$HARNESS_ENV_FILE" ]]; then
    die 3 "env file is not readable"
  fi
  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    line="${line#export }"
    [[ "$line" =~ ^(GLIA_HARNESS_[A-Z0-9_]+)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    value="${value#"${value%%[![:space:]]*}"}"
    if [[ "$value" == \"*\"* ]]; then
      value="${value#\"}"; value="${value%%\"*}"
    elif [[ "$value" == \'*\'* ]]; then
      value="${value#\'}"; value="${value%%\'*}"
    else
      [[ "$value" == \#* ]] && value=""
      value="${value%%[[:space:]]#*}"
      value="${value%"${value##*[![:space:]]}"}"
    fi
    if [[ -n "${!key:-}" ]]; then
      continue
    fi
    printf -v "$key" '%s' "$value"
    export "${key?}"
  done < "$HARNESS_ENV_FILE"
}

# Prints the names of the given variables that are empty. Never their values.
missing_vars() {
  local name out=()
  for name in "$@"; do
    [[ -z "${!name:-}" ]] && out+=("$name")
  done
  printf '%s\n' "${out[@]+"${out[@]}"}"
}

require_vars() {
  local missing
  missing="$(missing_vars "$@" | tr '\n' ' ')"
  missing="${missing% }"
  [[ -z "${missing// /}" ]] || die 1 "missing variable(s) in env file: $missing"
}

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

abs_path() { (cd "$1" 2>/dev/null && pwd -P); }

# Verifies that $1 is a widgets working copy and prints its absolute path.
resolve_widgets_worktree() {
  local wt="${1:-}"
  [[ -n "$wt" ]] || die 2 "worktree path required"
  local abs
  abs="$(abs_path "$wt")" || die 3 "worktree not found: $wt"
  [[ -d "$abs/GliaWidgets.xcworkspace" ]] || die 3 "not an ios-sdk-widgets working copy: $abs"
  git -C "$abs" rev-parse --git-dir >/dev/null 2>&1 || die 3 "not a git working copy: $abs"
  printf '%s\n' "$abs"
}

# Ticket inferred from ~/.glia-mobile-loop/worktrees/<ticket>/<repo>, else empty.
ticket_from_worktree() {
  local wt="$1" root
  root="$(abs_path "$HARNESS_WORKTREES" 2>/dev/null || true)"
  [[ -n "$root" ]] || return 0
  case "$wt" in
    "$root"/*/*) local rest="${wt#"$root"/}"; printf '%s\n' "${rest%%/*}" ;;
  esac
}

# Sets TICKET, RUN_DIR and DERIVED_DATA for a widgets worktree.
#   $1 worktree (absolute), $2 value of --run (may be empty)
setup_run() {
  local wt="$1" run="${2:-}" inferred
  inferred="$(ticket_from_worktree "$wt")"
  TICKET="${run:-${inferred:-_adhoc}}"
  [[ "$TICKET" =~ ^[A-Za-z0-9._-]+$ ]] || die 2 "invalid --run value: $TICKET"
  RUN_DIR="$HARNESS_SKILL_DIR/runs/$TICKET"
  mkdir -p "$RUN_DIR/logs"
  if [[ -n "$inferred" ]]; then
    DERIVED_DATA="$HARNESS_DD_ROOT/$inferred"
  else
    DERIVED_DATA="$HARNESS_DD_ROOT/_path-$(printf '%s' "$wt" | shasum | cut -c1-10)"
  fi
  mkdir -p "$DERIVED_DATA"
  track_cost
}

# Cost tracking is enforced here, not left to the model: the first script of a run records its start,
# and every script refreshes runs/<ticket>/cost.md when it exits (in the background, never blocking).
track_cost() {
  "$HARNESS_SCRIPTS_DIR/run-cost" "$TICKET" --touch >/dev/null 2>&1 || true
  trap '("$HARNESS_SCRIPTS_DIR/run-cost" "$TICKET" --quiet >/dev/null 2>&1 &)' EXIT
}

new_log() { printf '%s/logs/%s-%s.log\n' "$RUN_DIR" "$1" "$(now_stamp)"; }

app_product_path() { printf '%s/Build/Products/Debug-iphonesimulator/%s.app\n' "$DERIVED_DATA" "$TEST_APP_SCHEME"; }

# Records a non-secret KEY=VALUE in runs/<ticket>/harness.env (for later tooling).
record_run_value() {
  local key="$1" value="$2" file="$RUN_DIR/harness.env"
  touch "$file"
  grep -v "^$key=" "$file" > "$file.tmp" 2>/dev/null || true
  printf '%s=%s\n' "$key" "$value" >> "$file.tmp"
  mv "$file.tmp" "$file"
}

# ---------------------------------------------------------------------------
# Simulator
# ---------------------------------------------------------------------------

# Prints the UDID of the dedicated harness simulator, creating it when missing.
harness_sim_udid() {
  local udid
  udid="$(xcrun simctl list devices -j 2>/dev/null | /usr/bin/python3 -c '
import json, sys
name = sys.argv[1]
for devices in json.load(sys.stdin)["devices"].values():
    for d in devices:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["udid"]); sys.exit(0)
' "$HARNESS_SIM_NAME")"
  if [[ -z "$udid" ]]; then
    local runtime
    runtime="$(xcrun simctl list runtimes -j 2>/dev/null | /usr/bin/python3 -c '
import json, sys
ios = [r for r in json.load(sys.stdin)["runtimes"] if r.get("platform") == "iOS" and r.get("isAvailable")]
ios.sort(key=lambda r: [int(x) for x in r["version"].split(".")])
print(ios[-1]["identifier"] if ios else "")
')"
    [[ -n "$runtime" ]] || die 3 "no iOS simulator runtime is installed (xcodebuild -downloadPlatform iOS)"
    udid="$(xcrun simctl create "$HARNESS_SIM_NAME" "$HARNESS_SIM_TYPE" "$runtime" 2>/dev/null)" \
      || die 4 "could not create simulator '$HARNESS_SIM_NAME'"
  fi
  printf '%s\n' "$udid"
}

sim_destination() { printf 'platform=iOS Simulator,id=%s\n' "$1"; }

# ---------------------------------------------------------------------------
# xcodebuild helpers
# ---------------------------------------------------------------------------

XCODEBUILD_COMMON_FLAGS=(-scmProvider system -skipPackagePluginValidation -skipMacroValidation)

# Prints up to $2 (default 5) distinct error lines from an xcodebuild log, first real error first,
# then a "... and N more" line when the log holds more.
first_errors() {
  local log="$1" max="${2:-5}"
  grep -E '(^|: )(fatal )?error: |^xcodebuild: error:|^error: |Testing failed:|^[[:space:]]+[^ ].*\(in target ' "$log" 2>/dev/null \
    | grep -vE '^\s*$|warning: |^note: ' \
    | sed -E 's/^[[:space:]]+//' \
    | awk '!seen[$0]++' \
    | awk -v max="$max" 'NR<=max{print} END{if(NR>max) printf "... and %d more error line(s) in the log\n", NR-max}'
}

# Classifies a failed xcodebuild log: prints "infra" or "code".
classify_failure() {
  local log="$1"
  if grep -qE 'Could not resolve package dependencies|Failed to clone repository|failed downloading|Unable to boot|Unable to find a destination|Failed to install or launch the test runner|Test runner never began executing|The request was denied by service delegate' "$log"; then
    echo infra
  elif grep -qE '(^|: )error: ' "$log"; then
    echo code
  else
    echo infra
  fi
}

# Summarises an .xcresult bundle. Prints counts and failing tests; sets nothing.
# Output lines: "counts <total> <passed> <failed> <skipped>" then "fail <name> | <message>".
xcresult_summary() {
  local bundle="$1"
  xcrun xcresulttool get test-results summary --path "$bundle" --compact 2>/dev/null | /usr/bin/python3 -c '
import json, sys
try:
    s = json.load(sys.stdin)
except Exception:
    sys.exit(1)
print("counts", s.get("totalTestCount", 0), s.get("passedTests", 0), s.get("failedTests", 0), s.get("skippedTests", 0))
for f in s.get("testFailures", []):
    name = f.get("testIdentifierString") or f.get("testName", "?")
    target = f.get("targetName", "")
    msg = " ".join((f.get("failureText") or "").split())
    if len(msg) > 200:
        msg = msg[:200] + " ... [cut; full text in the result bundle]"
    print("fail", (target + "/" if target and not name.startswith(target) else "") + name, "|", msg)
'
}
