# Sourced by check-env-ios.sh and load-config.sh. Works in bash and zsh.

# Prints the key's value from local.properties in the repo root, read as Java properties. Fails when the key is not there.
# Callers only test or export the value, because values can be secrets and the output lands in chat.
prop() { # key
  local file
  file="$(git rev-parse --show-toplevel 2>/dev/null)/local.properties"
  [ -f "$file" ] && awk -v k="$1" '
    /^[ \t]*([#!]|$)/ { next }
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (index(line, k) != 1) next
      rest = substr(line, length(k) + 1)
      # Skips a longer key that starts with this one, such as GLIA_SITE_ID_OLD.
      if (rest != "" && rest !~ /^[ \t=:]/) next
      sub(/^[ \t]*[=:]?[ \t]*/, "", rest)
      sub(/[ \t\r]+$/, "", rest)
      value = rest
      found = 1
    }
    END { if (!found) exit 1; print value }' "$file"
}
