#!/usr/bin/env bash
# Checks the tools the test app needs and prints one row per check, with a few words on what each tool does.
# Then it shows which config keys are set and where, and which Core SDK the build uses.
# It never prints paths, UDIDs, device names or config values, because the output lands in chat and this repo is public.
# Usage: check-env.sh [tools|devices|config]. No argument prints every section.
# Exits 0 when every required row is ok and the Xcode project does not bundle local.properties. Other recommended and config rows
# never change the exit code. devices always exits 0.
set -u

here=$(cd "$(dirname "$0")" && pwd)
cd "$(git -C "$here" rev-parse --show-toplevel)" || exit 1
. "$here/config.sh"

status=0
see="See README.md, Requirements"

row() { # kind ok|missing name about [note]
  [ "$1" = required ] && [ "$2" = missing ] && status=1
  printf '%-11s %-8s %-21s %s\n' "$1" "$2" "$3" "$4"
  [ -n "${5:-}" ] && printf '%12s%s\n' "" "$5"
}

# Prints the first number after the given text, such as 27 for "Xcode 27.3".
major_minor() { # text-before-version command...
  "${@:2}" 2>/dev/null | sed -n "s/.*$1 \([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1 \2/p" | head -n 1
}

at_least() { # "major minor" wanted-major wanted-minor
  [ -n "$1" ] || return 1
  set -- $1 "$2" "$3"
  [ "$1" -gt "$3" ] || { [ "$1" -eq "$3" ] && [ "$2" -ge "$4" ]; }
}

check_tools() {
  local about="builds the app and runs the simulators"
  if at_least "$(major_minor Xcode xcodebuild -version)" 26 0; then
    row required ok "Xcode 26+" "$about"
  else
    row required missing "Xcode 26+" "$about" "$see"
  fi

  # xcodebuild and simctl fail with the Command Line Tools alone.
  about="xcodebuild uses the full Xcode"
  case "$(xcode-select -p 2>/dev/null)" in
    *.app/Contents/Developer) row required ok "Xcode selected" "$about" ;;
    *) row required missing "Xcode selected" "$about" "Point xcode-select at Xcode.app with xcode-select -s (needs sudo)." ;;
  esac

  about="the compiler the project needs"
  if at_least "$(major_minor 'Swift version' swift --version)" 6 2; then
    row required ok "Swift 6.2+" "$about"
  else
    row required missing "Swift 6.2+" "$about" "$see"
  fi

  about="the iOS system a simulator runs"
  if xcrun simctl list runtimes available 2>/dev/null | grep -q '^iOS '; then
    row required ok "iOS runtime" "$about"
  else
    row required missing "iOS runtime" "$about" "Install one in Xcode, Settings, Components."
  fi

  about="runs scripts/ui.py and reads JSON"
  if command -v python3 >/dev/null 2>&1; then
    row required ok python3 "$about"
  else
    row required missing python3 "$about" "Install the Xcode Command Line Tools or python3 from Homebrew."
  fi

  # AXe is pinned on purpose: a third-party tap with one maintainer. Upgrade only after reading the release.
  about="reads and taps the simulator screen"
  if ! command -v axe >/dev/null 2>&1; then
    row recommended missing AXe "$about" \
      "brew install cameroncooke/axe/axe, then brew pin axe. Without it, the skill falls back to mobile-mcp."
  elif brew list --pinned 2>/dev/null | grep -qx axe; then
    row recommended ok AXe "$about"
  else
    row recommended ok AXe "$about" "not pinned: run brew pin axe"
  fi

  # The fallback when AXe is missing. Claude Code starts it from .mcp.json with npx.
  about="reads and taps the screen without AXe"
  if ! grep -q '"mobile-mcp"' .mcp.json 2>/dev/null; then
    row recommended missing mobile-mcp "$about" "Not in .mcp.json. Run /setup, iOS Simulator."
  elif ! command -v npx >/dev/null 2>&1; then
    row recommended missing mobile-mcp "$about" "Needs Node.js for npx. Run /setup, iOS Simulator."
  else
    row recommended ok mobile-mcp "$about"
  fi

  about="fetches large files the repo keeps in LFS"
  if git lfs version >/dev/null 2>&1; then
    row required ok git-lfs "$about"
  else
    row required missing git-lfs "$about" "$see"
  fi
}

# Prints the command's output. Prints nothing and fails when it takes longer than the given seconds.
briefly() { # seconds command...
  local out pid tenths=0
  out=$(mktemp) || return
  "${@:2}" >"$out" 2>/dev/null &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$tenths" -ge "$(($1 * 10))" ]; then
      { kill "$pid"; wait "$pid"; } 2>/dev/null
      rm -f "$out"
      return 1
    fi
    sleep 0.1
    tenths=$((tenths + 1))
  done
  cat "$out"
  rm -f "$out"
}

check_devices() {
  local booted=0 phones=0 connected=0 sims devices total
  if sims=$(briefly 10 xcrun simctl list devices available -j); then
    read -r booted phones < <(echo "$sims" | python3 -I -c '
import json, sys
groups = json.load(sys.stdin)["devices"]
ios = [d for runtime, devices in groups.items() if ".iOS-" in runtime for d in devices]
print(sum(d["state"] == "Booted" for d in ios), sum(d["name"].startswith("iPhone") for d in ios))')
  fi
  # Paired phones stay in the list when unplugged. A wired or Wi-Fi transport means it is reachable now.
  if devices=$(briefly 10 xcrun devicectl list devices --json-output - -q); then
    connected=$(echo "$devices" | python3 -I -c '
import json, sys
devices = json.load(sys.stdin).get("result", {}).get("devices", [])
print(sum(
    d.get("hardwareProperties", {}).get("deviceType") == "iPhone"
    and d.get("connectionProperties", {}).get("transportType") in ("wired", "localNetwork")
    and d.get("connectionProperties", {}).get("tunnelState") != "unavailable"
    for d in devices))' 2>/dev/null || echo 0)
  fi
  total=$((phones + connected))
  local counts="where the app runs: $booted booted, $phones iPhone simulators, $connected connected iPhones"
  if [ "$total" -gt 0 ]; then
    row optional ok "simulator or iPhone" "$counts"
  else
    row optional missing "simulator or iPhone" "$counts" \
      "Create an iPhone simulator in Xcode, Window, Devices and Simulators, or connect an iPhone."
  fi
}

config_row() { # state key source needed-when
  printf '%-11s %-8s %-21s %-16s %s\n' config "$1" "$2" "$3" "$4"
}

# A key in local.properties wins, even with an empty value. The environment counts only when the key is not there.
config() { # key needed-when
  local value
  if value=$(prop "$1"); then
    if [ -n "$value" ]; then config_row set "$1" local.properties "$2"; else config_row empty "$1" local.properties "$2"; fi
  elif [ -n "${!1:-}" ]; then
    config_row set "$1" env "$2"
  else
    config_row unset "$1" - "$2"
  fi
}

check_config() {
  config_row state key source "needed when"
  config GLIA_SITE_ID "always"
  config GLIA_QUEUE_ID "always. For a GVA test, the GVA queue"
  config GLIA_REGION "eu, us or a custom domain. Unset means beta"
  config GLIA_JWT "authentication and Secure Conversations"
  config GLIA_HUB_URL "only when the agent drives the Hub"

  # The skill read local.env before. It is not read any more, so a leftover file looks like missing config.
  if [ -f local.env ]; then
    config_row moved local.env - "no longer read. Move its keys to local.properties, then delete local.env"
  fi

  # Xcode adds a file created in Xcode to the selected target, which would copy the secrets into the app.
  if grep -q "local\.properties" GliaWidgets.xcodeproj/project.pbxproj; then
    config_row bundled local.properties xcodeproj "the Xcode project lists local.properties. Remove the reference, keep the file"
    status=1
  fi

  # scripts/local-core writes this manifest. SwiftPM prefers it over Package.swift.
  local released manifest checkout
  released=$(sed -n 's#.*ios-bundle/releases/download/\([^/]*\)/GliaCoreSDK\.xcframework.*#\1#p' WidgetsDependencies/Package.swift)
  manifest=$(ls WidgetsDependencies/Package@swift-*.swift 2>/dev/null | head -n 1)
  if ! scripts/local-core status 2>/dev/null | grep -q '^\[on\]'; then
    config_row ok "Core SDK" local-core "released $released"
  else
    checkout=$(sed -n 's/^let checkout = "\(.*\)"$/\1/p' "$manifest")
    if [ -d "$checkout/GliaCoreSDK" ]; then
      config_row ok "Core SDK" local-core "local checkout"
    else
      config_row missing "Core SDK" local-core "local, but the checkout is missing. Run scripts/local-core disable or enable"
    fi
  fi
}

case "${1:-}" in
  "") check_tools; check_devices; echo; check_config; exit "$status" ;;
  tools) check_tools; exit "$status" ;;
  devices) check_devices; exit 0 ;;
  config) check_config; exit "$status" ;;
  *) echo "Usage: check-env.sh [tools|devices|config]" >&2; exit 2 ;;
esac
