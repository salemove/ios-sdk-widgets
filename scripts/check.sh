#!/bin/bash
#
# The fast checks: SwiftLint, then the build and unit tests of GliaWidgetsTests.
# Exits non-zero if any of them fails.
#
# The commands are those of .github/workflows/swiftlint.yml and pull-request.yml.
# Change them together. The snapshot tests and the device build of GliaTestApp
# are slower and stay in CI.
#
# Build products and packages go to .build/check inside the checkout, so git
# worktrees do not share them.
#
# Usage: scripts/check.sh
#   CHECK_SIMULATOR_NAME and CHECK_SIMULATOR_OS pick another simulator.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

WORKSPACE=GliaWidgets.xcworkspace
SCHEME=GliaWidgetsTests
SIMULATOR_NAME="${CHECK_SIMULATOR_NAME:-iPhone 16}"
SIMULATOR_OS="${CHECK_SIMULATOR_OS:-18.6}"
BUILD_DIR="$PWD/.build/check"
PACKAGES_DIR="$BUILD_DIR/spm"
DERIVED_DATA_DIR="$BUILD_DIR/DerivedData"
LOG_DIR="$BUILD_DIR/logs"

mkdir -p "$LOG_DIR"

# Names the working tree by the tree object it would make, without touching the
# real index. .claude/hooks/pre-commit-check.sh computes the same value.
working_tree_id() {
  local index tree
  index=$(mktemp "${TMPDIR:-/tmp}/check-index.XXXXXX")
  cp "$(git rev-parse --git-path index)" "$index"
  tree=$(GIT_INDEX_FILE="$index" git add -A > /dev/null 2>&1 && GIT_INDEX_FILE="$index" git write-tree)
  rm -f "$index"
  echo "$tree"
}
tree_at_start=$(working_tree_id 2> /dev/null || true)

for tool in swiftlint xcodebuild jq; do
  if ! command -v "$tool" > /dev/null; then
    echo "error: $tool is not installed" >&2
    exit 1
  fi
done

# xcodebuild refuses a name that matches two simulators, so the destination is
# an identifier. A missing simulator is an error: creating one here would hide
# that the machine differs from CI.
runtime=$(xcrun simctl list runtimes -j \
  | jq -r --arg os "$SIMULATOR_OS" '.runtimes[] | select(.isAvailable and .platform == "iOS" and .version == $os) | .identifier' \
  | head -n 1)
simulator=""
if [ -n "$runtime" ]; then
  simulator=$(xcrun simctl list devices -j \
    | jq -r --arg runtime "$runtime" --arg name "$SIMULATOR_NAME" '.devices[$runtime][]? | select(.isAvailable and .name == $name) | .udid' \
    | head -n 1)
fi
if [ -z "$simulator" ]; then
  echo "error: no '$SIMULATOR_NAME' simulator on iOS $SIMULATOR_OS. Create it in Xcode, or set CHECK_SIMULATOR_NAME and CHECK_SIMULATOR_OS." >&2
  exit 1
fi

if compgen -G "WidgetsDependencies/Package@swift-*.swift" > /dev/null; then
  echo "note: GliaCoreSDK is built from a local checkout (scripts/local-core status). CI uses the released xcframework."
fi

# Runs one step with its output in a log file. On failure prints the lines that
# name the problem, then the end of the log, and stops.
run_step() {
  local name=$1
  shift
  local log="$LOG_DIR/$name.log"
  local started=$SECONDS
  echo "==> $name"
  if "$@" > "$log" 2>&1; then
    echo "    passed in $((SECONDS - started))s"
    return
  fi
  echo "    FAILED in $((SECONDS - started))s. Full log: $log"
  grep -E ": error: |Test Case .* failed|✘" "$log" | head -n 30 || true
  echo "    ..."
  tail -n 25 "$log"
  exit 1
}

run_step lint swiftlint lint --config .swiftlint.yml

run_step resolve xcodebuild -resolvePackageDependencies \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -clonedSourcePackagesDirPath "$PACKAGES_DIR" \
  -scmProvider system

run_step build xcodebuild build-for-testing \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -destination 'generic/platform=iOS Simulator' \
  -clonedSourcePackagesDirPath "$PACKAGES_DIR" \
  -derivedDataPath "$DERIVED_DATA_DIR" \
  -skipPackageUpdates \
  -enableCodeCoverage NO \
  ARCHS=arm64

run_step test xcodebuild test-without-building \
  -workspace "$WORKSPACE" \
  -scheme "$SCHEME" \
  -destination "platform=iOS Simulator,id=$simulator" \
  -clonedSourcePackagesDirPath "$PACKAGES_DIR" \
  -derivedDataPath "$DERIVED_DATA_DIR" \
  -skipPackageUpdates \
  -enableCodeCoverage NO

# Record the tree that passed, so the commit hook does not check it again. Not
# recorded if files changed while the checks ran.
if [ -n "$tree_at_start" ] && [ "$(working_tree_id 2> /dev/null || true)" = "$tree_at_start" ]; then
  echo "$tree_at_start" > "$BUILD_DIR/last-passed-tree"
fi

echo "All checks passed in ${SECONDS}s"
