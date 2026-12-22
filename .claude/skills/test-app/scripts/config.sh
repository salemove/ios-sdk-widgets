# Reads a config key for the scripts here. Source it from the repo root, where local.env lives.
# A key in local.env wins, even with an empty value. The environment counts only when the key is not there.
value() { # key
  if [ -f local.env ] && grep -q "^$1=" local.env; then
    sed -n "s/^$1=//p" local.env | head -n 1
  else
    printenv "$1"
  fi
}
