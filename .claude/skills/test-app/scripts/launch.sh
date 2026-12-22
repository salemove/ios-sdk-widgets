#!/usr/bin/env bash
# Launches GliaTestApp with the config from local.properties or the environment, and writes the app's console to a file.
# The app applies CONFIGURATION_URL each time it becomes active, also after a system alert closes. So a normal launch
# keeps re-applying local.properties, and a queue picked in Settings is lost. --saved launches without it, so the settings
# saved in the app stay. The values never reach a command line or the output. The log drops lines that can carry
# chat text, the site ID or a token, and masks the config values in the rest.
# Usage: launch.sh [--saved] <simulator-udid> <log-file>
#        launch.sh [--saved] --device <device-id> <log-file>    a connected iPhone (not yet tried)
# It runs until the app exits, so start it in the background.
set -u

here=$(cd "$(dirname "$0")" && pwd)
cd "$(git -C "$here" rev-parse --show-toplevel)" || exit 1

saved=0
target=simulator
while [ "${1:-}" = --saved ] || [ "${1:-}" = --device ]; do
  if [ "$1" = --saved ]; then saved=1; else target=device; fi
  shift
done
[ $# -eq 2 ] || { sed -n 's/^# Usage: /Usage: /p; s/^#        /       /p' "$here/launch.sh" >&2; exit 2; }
id=$1
log=$2
. "$here/config.sh"

# Core takes only the scheme and host of a custom URL (GliaCore.Region.custom).
region=$(value GLIA_REGION)
case "$region" in
  "" | beta) env=beta ;;
  eu | us | http://* | https://*) env=$region ;;
  *) env="https://$region" ;;
esac

# WebChatConnector.SocketManager logs whole chat payloads. DeeplinksService prints a link it cannot parse, site ID included.
redact() {
  GLIA_SITE_ID=$(value GLIA_SITE_ID) GLIA_QUEUE_ID=$(value GLIA_QUEUE_ID) GLIA_JWT=$(value GLIA_JWT) python3 -I -u -c '
import os, sys
masks = [(os.environ[k], k) for k in ("GLIA_SITE_ID", "GLIA_QUEUE_ID", "GLIA_JWT") if os.environ[k]]
dropped = ("WebChatConnector.SocketManager", "URL is not valid", "Token=")
for line in sys.stdin:
    if any(text in line for text in dropped):
        continue
    for secret, name in masks:
        line = line.replace(secret, "<" + name + ">")
    sys.stdout.write(line)'
}

# The launch tools pass variables with this prefix to the app. export is a shell builtin, so no command line shows them.
if [ "$target" = simulator ]; then prefix=SIMCTL_CHILD_; else prefix=DEVICECTL_CHILD_; fi
export "${prefix}SET_ANIMATION_ENABLED=false"
if [ "$saved" = 1 ]; then
  unset "${prefix}CONFIGURATION_URL"
else
  export "${prefix}CONFIGURATION_URL=gliatestapp://configure?site_id=$(value GLIA_SITE_ID)&env=$env&queue_id=$(value GLIA_QUEUE_ID)"
fi

if [ "$target" = simulator ]; then
  xcrun simctl launch --console-pty --terminate-running-process "$id" com.glia.GliaTestApp 2>&1 | redact >"$log"
else
  xcrun devicectl device process launch --console --terminate-existing --device "$id" com.glia.GliaTestApp 2>&1 | redact >"$log"
fi
