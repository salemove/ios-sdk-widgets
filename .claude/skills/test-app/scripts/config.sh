# Reads a config key for the scripts here. Source it from the repo root, where local.properties lives.
# local.properties is read as Java properties, the same as on Android: KEY=value, KEY = value or KEY: value, one per line,
# with # and ! comment lines. So the file from the Android Widgets repo works here too.
# A key in local.properties wins, even with an empty value. The environment counts only when the key is not there.

# Prints the key's value from local.properties. Fails when the key is not there.
# Callers only test, mask or pass on the value, because values can be secrets and the output lands in chat.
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
      sub(/[ \t\r]+$/, "", rest)
      value = rest
      found = 1
    }
    END { if (!found) exit 1; print value }' local.properties
}

value() { # key
  prop "$1" || printenv "$1"
}
