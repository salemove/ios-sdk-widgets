#!/bin/bash
#
# Finds or creates the simulator named in a destination such as
# "platform=iOS Simulator,name=iPhone 16,OS=18.6" and waits until it has booted.
#
# pull-request.yml runs this in the background while the tests are being built:
# on a fresh runner the simulator service takes a few minutes to answer and boot.
#
# Usage: prepare_ci_simulator.sh <destination>

set -euo pipefail

destination=$1
name=$(sed -n 's/.*name=\([^,]*\).*/\1/p' <<< "$destination")
os=$(sed -n 's/.*OS=\([^,]*\).*/\1/p' <<< "$destination")

# A hosted runner sometimes starts with no runtimes listed.
runtime=""
for _ in $(seq 1 12); do
  runtime=$(xcrun simctl list runtimes -j \
    | jq -r --arg os "$os" '.runtimes[] | select(.isAvailable and .platform == "iOS" and .version == $os) | .identifier' \
    | head -n 1)
  [ -n "$runtime" ] && break
  sleep 5
done
if [ -z "$runtime" ]; then
  echo "::error::The iOS $os simulator runtime is not available on this runner"
  xcrun simctl list runtimes
  exit 1
fi

udid=$(xcrun simctl list devices -j \
  | jq -r --arg runtime "$runtime" --arg name "$name" '.devices[$runtime][]? | select(.isAvailable and .name == $name) | .udid' \
  | head -n 1)
if [ -z "$udid" ]; then
  udid=$(xcrun simctl create "$name" "$name" "$runtime")
  echo "Created simulator $name ($udid)"
fi
xcrun simctl bootstatus "$udid" -b
