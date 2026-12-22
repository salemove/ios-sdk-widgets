#!/usr/bin/env bash
# Checks the tools the test app needs and prints one row per check, with a few words on what each tool does.
# Then it shows which config keys are set and where, and which Core SDK the build uses.
# It never prints paths, serials, AVD names or config values, because the output lands in chat and this repo is public.
# Usage: check-env.sh [tools|devices|config]. No argument prints every section.
# Exits 0 when every required row is ok. Optional and config rows never change the exit code. devices and config always exit 0.
set -u

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 1

status=0
quiet=""
see() { echo "See README.md, Development setup, step $1"; }

row() { # kind ok|missing name about [note]
  [ "$1" = required ] && [ "$2" = missing ] && status=1
  [ -n "$quiet" ] && return
  printf '%-9s %-8s %-21s %s\n' "$1" "$2" "$3" "$4"
  [ -n "${5:-}" ] && printf '%10s%s\n' "" "$5"
}

reports_21() { "$1" -version 2>&1 | grep -q 'version "21[."]'; }

tool() { # kind name sdk-relative-path step about [note when missing]. Sets found to the command to call.
  local missing_note
  missing_note="$(see "$4")"
  [ -n "${6:-}" ] && missing_note="$6. $missing_note"
  found=""
  if command -v "$2" >/dev/null 2>&1; then
    found="$2"
    row "$1" ok "$2" "$5"
  elif [ -n "$sdk" ] && [ -x "$sdk/$3" ]; then
    found="$sdk/$3"
    row "$1" ok "$2" "$5" "not on PATH, call <sdk>/$3"
  else
    row "$1" missing "$2" "$5" "$missing_note"
  fi
}

# Also sets adb and emulator, which check_devices calls.
check_tools() {
  # Gradle reads sdk.dir first and ANDROID_HOME only when sdk.dir is missing.
  local about_sdk="the Android build tools and platforms Gradle uses"
  sdk=""
  [ -f local.properties ] && sdk=$(sed -n 's/^sdk\.dir=//p' local.properties | head -n 1)
  [ -z "$sdk" ] && sdk="${ANDROID_HOME:-}"
  if [ -n "$sdk" ] && [ -d "$sdk" ]; then
    row required ok "Android SDK location" "$about_sdk"
  else
    sdk=""
    row required missing "Android SDK location" "$about_sdk" "$(see 1)"
  fi

  if command -v java >/dev/null 2>&1 || { [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; }; then
    row required ok "java" "runs Gradle"
  else
    row required missing "java" "runs Gradle" "$(see 3)"
  fi

  # The build uses a Java 21 toolchain, and Gradle does not download one.
  local about_jdk="the Java version the build toolchain needs"
  local jdk21=missing
  if [ "$(uname)" = Darwin ]; then
    /usr/libexec/java_home -v 21 >/dev/null 2>&1 && jdk21=ok
  else
    { [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ] && reports_21 "$JAVA_HOME/bin/java"; } && jdk21=ok
    { command -v java >/dev/null 2>&1 && reports_21 java; } && jdk21=ok
    # Package managers and SDKMAN install JDKs here without putting them on PATH.
    for candidate in /usr/lib/jvm/*/bin/java "$HOME"/.sdkman/candidates/java/*/bin/java; do
      [ "$jdk21" = ok ] && break
      [ -x "$candidate" ] && reports_21 "$candidate" && jdk21=ok
    done
  fi
  if [ "$jdk21" = ok ]; then
    row required ok "JDK 21" "$about_jdk"
  else
    row required missing "JDK 21" "$about_jdk" "$(see 3)"
  fi

  tool required adb platform-tools/adb 2 "installs the app, talks to phones and emulators"
  adb="$found"
  tool optional emulator emulator/emulator 2 "runs a virtual phone (an AVD) on this computer" \
    "needed only for an emulator target"
  emulator="$found"

  local about_cli="Google's CLI: reads and taps the screen, runs apksim"
  if command -v android >/dev/null 2>&1; then
    row optional ok "android CLI" "$about_cli"
  else
    row optional missing "android CLI" "$about_cli" "$(see 4)"
  fi
}

# Prints the command's output. Prints nothing and fails when it takes longer than the given seconds.
# adb devices can start the adb server first, which takes a few seconds.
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
  local counts="" total=0 notready=0 connected devices avds noun
  if [ -n "$adb" ] && devices=$(briefly 10 "$adb" devices); then
    # A running apksim shows twice, as 127.0.0.1:5585 and emulator-5584. Count it once.
    read -r connected notready < <(echo "$devices" | awk -F'\t' '
      $2 == "device" { n++; if ($1 == "127.0.0.1:5585") sim = 1; if ($1 == "emulator-5584") twin = 1 }
      $2 == "unauthorized" || $2 == "offline" { w++ }
      END { print n - (sim && twin), w + 0 }')
    counts="$connected connected"
    [ "$notready" -gt 0 ] && counts="$counts, $notready not ready"
    total=$connected
  fi
  if [ -n "$emulator" ] && avds=$(briefly 10 "$emulator" -list-avds); then
    # AVD names allow only these characters, so this skips any log line the emulator prints.
    avds=$(echo "$avds" | grep -cE '^[A-Za-z0-9._-]+$')
    noun=AVDs
    [ "$avds" = 1 ] && noun=AVD
    counts="${counts:+$counts, }$avds $noun"
    total=$((total + avds))
  fi
  if [ -n "$counts" ]; then
    if [ "$total" -gt 0 ]; then
      row optional ok "device or emulator" "where the app runs: $counts"
    elif [ "$notready" -gt 0 ]; then
      row optional missing "device or emulator" "where the app runs: $counts" \
        "Unlock the phone and accept the USB debugging prompt."
    else
      row optional missing "device or emulator" "where the app runs: $counts" \
        "Connect a phone with USB debugging, or create an AVD in Android Studio's Device Manager."
    fi
  fi
}

# Prints the key's value from local.properties, read as Java properties. Fails when the key is not there.
# Callers only test the value, because values can be secrets and the output lands in chat.
prop() { # key
  [ -f local.properties ] && awk -v k="$1" '
    /^[ \t]*([#!]|$)/ { next }
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (index(line, k) != 1) next
      rest = substr(line, length(k) + 1)
      # Skips a longer key that starts with this one, such as GLIA_SITE_ID_OLD.
      if (rest != "" && rest !~ /^[ \t=:]/) next
      sub(/^[ \t]*[=:]?[ \t]*/, "", rest)
      value = rest
      found = 1
    }
    END { if (!found) exit 1; print value }' local.properties
}

config_row() { # state key source needed-when
  printf '%-9s %-8s %-21s %-17s %s\n' config "$1" "$2" "$3" "$4"
}

# The test app reads these keys at build time (app/build.gradle, initEnvProperty).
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
  config FIREBASE_PROJECT_ID "push tests only"
  config FIREBASE_API_KEY "push tests only"
  config FIREBASE_APP_ID_DEBUG "push tests on the debug build"
  config FIREBASE_APP_ID "push tests on the release build"

  # Mirrors scripts/direct-core.gradle: local.properties wins over the environment. Only "true", in any case, turns direct Core on.
  local core_version direct=no core_source=- use_direct core_path
  core_version=$(sed -n 's/^dependency\.coreSdk\.version=//p' version.properties)
  if use_direct=$(prop dependency.coreSdk.useDirect); then
    core_source=local.properties
    [ "$(echo "$use_direct" | tr '[:upper:]' '[:lower:]')" = true ] && direct=yes
  elif [ -n "${CORE_SDK_USE_DIRECT+set}" ]; then
    core_source=env
    [ "$(echo "$CORE_SDK_USE_DIRECT" | tr '[:upper:]' '[:lower:]')" = true ] && direct=yes
  fi
  if [ "$direct" = no ]; then
    config_row ok "Core SDK" "$core_source" "released $core_version"
  else
    core_path=$(prop dependency.coreSdk.path)
    [ -z "$core_path" ] && core_path="${CORE_SDK_PATH:-../android-sdk}"
    if [ -e "$core_path" ]; then
      config_row ok "Core SDK" "$core_source" "direct, debug build only"
    else
      config_row missing "Core SDK" "$core_source" "direct, but the path is missing. The build uses released $core_version"
    fi
  fi
}

case "${1:-}" in
  "") check_tools; check_devices; echo; check_config; exit "$status" ;;
  tools) check_tools; exit "$status" ;;
  # The device row needs the adb and emulator commands, so the tool checks run without printing.
  devices) quiet=yes; check_tools; quiet=""; check_devices; exit 0 ;;
  config) check_config; exit 0 ;;
  *) echo "Usage: check-env.sh [tools|devices|config]" >&2; exit 2 ;;
esac
