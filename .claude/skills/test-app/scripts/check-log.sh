#!/bin/sh
# Checks an app console log from launch.sh for text that must not be in it: the config values, and the lines that
# launch.sh drops because they carry chat text, the site ID or a token. Prints only a name and a count, never a value.
# Usage: check-log.sh <log-file>. Exits 1 when any count is above 0.
set -u

[ $# -eq 1 ] || { echo "Usage: check-log.sh <log-file>" >&2; exit 2; }
case "$1" in /*) log=$1 ;; *) log=$PWD/$1 ;; esac
[ -r "$log" ] || { echo "cannot read the log file" >&2; exit 2; }

here=$(cd "$(dirname "$0")" && pwd)
cd "$(git -C "$here" rev-parse --show-toplevel)" || exit 2
. "$here/config.sh"

found=0
count() { # name text
  n=$(grep -cF -- "$2" "$log")
  printf '%s %s\n' "$1" "$n"
  [ "$n" -eq 0 ] || found=1
}

for key in GLIA_SITE_ID GLIA_QUEUE_ID GLIA_JWT GLIA_HUB_URL; do
  v=$(value "$key")
  [ -z "$v" ] || count "$key" "$v"
done
for text in WebChatConnector.SocketManager Token= 'URL is not valid'; do
  count "$text" "$text"
done
exit $found
