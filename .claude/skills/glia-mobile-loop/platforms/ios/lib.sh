# shellcheck shell=bash disable=SC2034
# iOS helpers for the glia-mobile-loop harness: simulator, xcodebuild, GliaTestApp. Source it, do not run it.
# Loads the shared helpers (scripts/lib.sh) first.

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../scripts" && pwd)/lib.sh"

HARNESS_IOS_DIR="$HARNESS_PLATFORMS_DIR/ios"

# Owner's decision (2026-12-10): latest installed iOS, not the CI runtime (18.6).
HARNESS_SIM_NAME="Harness iPhone 17"
HARNESS_SIM_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-17"

TEST_APP_SCHEME="GliaTestApp"
TEST_APP_BUNDLE_ID="com.glia.GliaTestApp"

# Verifies that $1 is a widgets working copy and prints its absolute path.
resolve_widgets_worktree() {
  local wt="${1:-}"
  [[ -n "$wt" ]] || die 2 "worktree path required"
  local abs
  abs="$(abs_path "$wt")" || die 3 "worktree not found: $wt"
  [[ -d "$abs/GliaWidgets.xcworkspace" ]] || die 3 "not a working copy of the iOS SDK (no GliaWidgets.xcworkspace): $abs"
  git -C "$abs" rev-parse --git-dir >/dev/null 2>&1 || die 3 "not a git working copy: $abs"
  printf '%s\n' "$abs"
}

app_product_path() { printf '%s/Build/Products/Debug-iphonesimulator/%s.app\n' "$DERIVED_DATA" "$TEST_APP_SCHEME"; }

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

# Prints the UDID of the simulator for snapshot tests, creating it when missing.
# Snapshot tests refuse to run on any device other than the one the reference images
# were recorded on (SnapshotTestCase.testedDevices), so they cannot use the harness simulator.
# Device type and iOS version come from repos.conf (SNAPSHOT_SIM_TYPE, SNAPSHOT_SIM_IOS).
snapshot_sim_udid() {
  local name="Harness Snapshots" runtime udid
  [[ -n "${SNAPSHOT_SIM_TYPE:-}" && -n "${SNAPSHOT_SIM_IOS:-}" ]] \
    || die 3 "SNAPSHOT_SIM_TYPE / SNAPSHOT_SIM_IOS missing in platforms/ios/repos.conf"
  runtime="$(xcrun simctl list runtimes -j 2>/dev/null | /usr/bin/python3 -c '
import json, sys
want = sys.argv[1]
for r in json.load(sys.stdin)["runtimes"]:
    if r.get("platform") == "iOS" and r.get("isAvailable") and r["version"].startswith(want):
        print(r["identifier"]); break
' "$SNAPSHOT_SIM_IOS")"
  [[ -n "$runtime" ]] || die 3 "snapshot tests need the iOS $SNAPSHOT_SIM_IOS simulator runtime, which is not installed"
  udid="$(xcrun simctl list devices -j 2>/dev/null | /usr/bin/python3 -c '
import json, sys
name, runtime, dtype = sys.argv[1:4]
for d in json.load(sys.stdin)["devices"].get(runtime, []):
    if d["name"] == name and d.get("isAvailable", True) and d.get("deviceTypeIdentifier") == dtype:
        print(d["udid"]); break
' "$name" "$runtime" "$SNAPSHOT_SIM_TYPE")"
  if [[ -z "$udid" ]]; then
    udid="$(xcrun simctl create "$name" "$SNAPSHOT_SIM_TYPE" "$runtime" 2>/dev/null)" \
      || die 4 "could not create simulator '$name'"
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
