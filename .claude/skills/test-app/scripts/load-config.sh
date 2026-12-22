# Source this, do not run it: . .claude/skills/test-app/scripts/load-config.sh
# Exports the test app config keys from local.properties in the repo root, and prints nothing.
# A key in local.properties wins, even with an empty value. A key that is not there keeps its environment value.
# Shell state does not last between commands, so source it in the same command that uses the values.
# Works in bash and zsh.

. "$(git rev-parse --show-toplevel)/.claude/skills/test-app/scripts/props.sh"

for _test_app_key in GLIA_SITE_ID GLIA_QUEUE_ID GLIA_REGION GLIA_JWT GLIA_HUB_URL; do
  if _test_app_value=$(prop "$_test_app_key"); then
    export "$_test_app_key=$_test_app_value"
  fi
done
unset _test_app_key _test_app_value
