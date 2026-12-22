#!/usr/bin/env bash
# iOS environment check, run through check-env.sh. Prints one row per check, with a few words on what each tool does.
# Then it shows which config keys are set and where, and which Core SDK the build uses.
# It never prints paths, UDIDs, device names or config values, because the output lands in chat.
# Usage: check-env.sh [tools|devices|config]. No argument prints every section.
# Exits 0 when every required row is ok. Optional and config rows never change the exit code. devices and config always exit 0.
set -u

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 1

status=0

row() { # kind ok|missing name about [note]
  [ "$1" = required ] && [ "$2" = missing ] && status=1
  printf '%-9s %-8s %-21s %s\n' "$1" "$2" "$3" "$4"
  [ -n "${5:-}" ] && printf '%10s%s\n' "" "$5"
}

check_tools() {
  local about_xcode="builds GliaTestApp. The repo needs Xcode 26 or later" version
  version=$(xcodebuild -version 2>/dev/null | sed -n 's/^Xcode \([0-9]*\).*/\1/p')
  if [ -z "$version" ]; then
    row required missing "Xcode" "$about_xcode" "Install Xcode from the App Store, then run: sudo xcode-select -s /Applications/Xcode.app"
  elif [ "$version" -lt 26 ]; then
    row required missing "Xcode" "$about_xcode" "The selected Xcode is $version. Select Xcode 26 or later with xcode-select."
  else
    row required ok "Xcode" "$about_xcode"
  fi

  local about_sim="installs and launches the app on a simulator"
  if xcrun simctl list runtimes 2>/dev/null | grep -q '^iOS '; then
    row required ok "iOS simulator" "$about_sim"
  else
    row required missing "iOS simulator" "$about_sim" "Add an iOS platform in Xcode, Settings, Components."
  fi

  local about_mcp="mobile-mcp: reads and taps the screen"
  if ! grep -q '"mobile-mcp"' .mcp.json 2>/dev/null; then
    row required missing "mobile-mcp" "$about_mcp" "Not in .mcp.json. Run /setup, iOS Simulator."
  elif ! command -v npx >/dev/null 2>&1; then
    row required missing "mobile-mcp" "$about_mcp" "Needs Node.js (npx). Run /setup, iOS Simulator."
  else
    row required ok "mobile-mcp" "$about_mcp"
  fi
}

check_devices() {
  local booted available phones
  booted=$(xcrun simctl list devices booted 2>/dev/null | grep -c '(Booted)')
  available=$(xcrun simctl list devices available 2>/dev/null | grep -cE '^ +iPhone')
  phones=$(xcrun devicectl list devices 2>/dev/null | grep -E '[[:space:]]available' | grep -cE '\((iPhone|iPad)[0-9]')
  local counts="$booted booted, $available iPhone simulators, $phones iPhone or iPad paired"
  if [ "$booted" -gt 0 ] || [ "$available" -gt 0 ] || [ "$phones" -gt 0 ]; then
    row optional ok "simulator or device" "where the app runs: $counts"
  else
    row optional missing "simulator or device" "where the app runs: $counts" \
      "Create an iPhone simulator in Xcode, Window, Devices and Simulators."
  fi
}

config_row() { # state key source needed-when
  printf '%-9s %-8s %-21s %-17s %s\n' config "$1" "$2" "$3" "$4"
}

. .claude/skills/test-app/scripts/props.sh

# GliaTestApp reads no config at build time. The skill reads these keys from local.properties or the environment
# and hands them to the app at launch (references/ios.md, step 2).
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
  config GLIA_REGION "eu, us or a custom URL. Unset means beta"
  config GLIA_JWT "authentication and Secure Conversations"
  config GLIA_HUB_URL "only when the agent drives the Hub"

  local core_version
  core_version=$(sed -n 's|.*releases/download/\([^/]*\)/GliaCoreSDK\.xcframework.*|\1|p' WidgetsDependencies/Package.swift | head -n 1)
  if scripts/local-core status 2>/dev/null | grep -q '^\[on\]'; then
    config_row ok "Core SDK" "local-core" "local checkout (scripts/local-core)"
  else
    config_row ok "Core SDK" "-" "released ${core_version:-unknown}"
  fi
}

case "${1:-}" in
  "") check_tools; check_devices; echo; check_config; exit "$status" ;;
  tools) check_tools; exit "$status" ;;
  devices) check_devices; exit 0 ;;
  config) check_config; exit 0 ;;
  *) echo "Usage: check-env.sh [tools|devices|config]" >&2; exit 2 ;;
esac
