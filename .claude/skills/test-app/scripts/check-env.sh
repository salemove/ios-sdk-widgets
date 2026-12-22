#!/usr/bin/env bash
# Runs the environment check for the platform of this repo: check-env-ios.sh or check-env-android.sh.
# Usage: check-env.sh [tools|devices|config]. Arguments and exit code are those of the platform script.
here="$(cd "$(dirname "$0")" && pwd)"
platform="$("$here/platform")" || exit 3
exec "$here/check-env-$platform.sh" "$@"
