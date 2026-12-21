# shellcheck shell=bash disable=SC2034
# Shared, platform-neutral helpers for the glia-mobile-loop harness scripts. Source it, do not run it.
# Platform helpers (simulator, build tool) live in platforms/<platform>/lib.sh.
#
# Exit codes used by every script:
#   0  success (gate passed / action done)
#   1  gate failed (compile error, failing test, lint violation, missing variable,
#      unsafe removal refused)
#   2  usage error
#   3  precondition missing (worktree, tool, device runtime, built app, env file, platform not set up)
#   4  infrastructure failure not caused by the code (package resolution, device
#      boot, build tool crashed without a compiler error, network)
#
# Secrets: values from the env file are never printed. Only variable NAMES appear
# in output and logs.

set -uo pipefail

HARNESS_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HARNESS_SKILL_DIR="$(dirname "$HARNESS_SCRIPTS_DIR")"
HARNESS_HOME="${GLIA_HARNESS_HOME:-$HOME/.glia-mobile-loop}"
HARNESS_ENV_FILE="${GLIA_HARNESS_ENV_FILE:-$HARNESS_HOME/env}"
HARNESS_WORKTREES="$HARNESS_HOME/worktrees"
HARNESS_DD_ROOT="$HARNESS_HOME/dd"

HARNESS_BASE_VARS=(GLIA_HARNESS_ENV GLIA_HARNESS_SITE_ID GLIA_HARNESS_QUEUE_ID GLIA_HARNESS_CDP_URL)

SCRIPT_NAME="$(basename "${0}")"

say()  { printf '%s: %s\n' "$SCRIPT_NAME" "$*"; }
warn() { printf '%s: warning: %s\n' "$SCRIPT_NAME" "$*" >&2; }
die()  { local code="$1"; shift; printf '%s: error: %s\n' "$SCRIPT_NAME" "$*" >&2; exit "$code"; }

now_stamp() { date +%Y%m%d-%H%M%S; }

# ---------------------------------------------------------------------------
# Environment file
# ---------------------------------------------------------------------------

# Reads KEY=VALUE lines for GLIA_HARNESS_* keys without evaluating them as shell.
# Accepts an optional `export ` prefix, surrounding quotes and trailing ` # comment`.
# A variable already set (non-empty) in the process environment wins over the file.
load_env() {
  if [[ ! -f "$HARNESS_ENV_FILE" ]]; then
    die 3 "env file not found (set GLIA_HARNESS_ENV_FILE or create ~/.glia-mobile-loop/env from env.example)"
  fi
  if [[ ! -r "$HARNESS_ENV_FILE" ]]; then
    die 3 "env file is not readable"
  fi
  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    line="${line#export }"
    [[ "$line" =~ ^(GLIA_HARNESS_[A-Z0-9_]+)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    value="${value#"${value%%[![:space:]]*}"}"
    if [[ "$value" == \"*\"* ]]; then
      value="${value#\"}"; value="${value%%\"*}"
    elif [[ "$value" == \'*\'* ]]; then
      value="${value#\'}"; value="${value%%\'*}"
    else
      [[ "$value" == \#* ]] && value=""
      value="${value%%[[:space:]]#*}"
      value="${value%"${value##*[![:space:]]}"}"
    fi
    if [[ -n "${!key:-}" ]]; then
      continue
    fi
    printf -v "$key" '%s' "$value"
    export "${key?}"
  done < "$HARNESS_ENV_FILE"
}

# Prints the names of the given variables that are empty. Never their values.
missing_vars() {
  local name out=()
  for name in "$@"; do
    [[ -z "${!name:-}" ]] && out+=("$name")
  done
  printf '%s\n' "${out[@]+"${out[@]}"}"
}

require_vars() {
  local missing
  missing="$(missing_vars "$@" | tr '\n' ' ')"
  missing="${missing% }"
  [[ -z "${missing// /}" ]] || die 1 "missing variable(s) in env file: $missing"
}

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

abs_path() { (cd "$1" 2>/dev/null && pwd -P); }

# Ticket inferred from ~/.glia-mobile-loop/worktrees/<ticket>/<repo>, else empty.
ticket_from_worktree() {
  local wt="$1" root
  root="$(abs_path "$HARNESS_WORKTREES" 2>/dev/null || true)"
  [[ -n "$root" ]] || return 0
  case "$wt" in
    "$root"/*/*) local rest="${wt#"$root"/}"; printf '%s\n' "${rest%%/*}" ;;
  esac
}

# Sets TICKET, RUN_DIR and DERIVED_DATA (the build output folder of this worktree) for a worktree.
#   $1 worktree (absolute), $2 value of --run (may be empty)
setup_run() {
  local wt="$1" run="${2:-}" inferred
  inferred="$(ticket_from_worktree "$wt")"
  TICKET="${run:-${inferred:-_adhoc}}"
  # A regression run lives one level down: runs/regression/<date>-<build>/.
  [[ "$TICKET" =~ ^(regression/)?[A-Za-z0-9._-]+$ ]] || die 2 "invalid --run value: $TICKET"
  RUN_DIR="$HARNESS_SKILL_DIR/runs/$TICKET"
  mkdir -p "$RUN_DIR/logs"
  if [[ -n "$inferred" ]]; then
    DERIVED_DATA="$HARNESS_DD_ROOT/$inferred"
  else
    DERIVED_DATA="$HARNESS_DD_ROOT/_path-$(printf '%s' "$wt" | shasum | cut -c1-10)"
  fi
  mkdir -p "$DERIVED_DATA"
  track_cost
}

# Cost tracking is enforced here, not left to the model: the first script of a run records its start,
# and every script refreshes runs/<ticket>/cost.md when it exits (in the background, never blocking).
track_cost() {
  "$HARNESS_SCRIPTS_DIR/run-cost" "$TICKET" --touch >/dev/null 2>&1 || true
  trap '("$HARNESS_SCRIPTS_DIR/run-cost" "$TICKET" --quiet >/dev/null 2>&1 &)' EXIT
}

new_log() { printf '%s/logs/%s-%s.log\n' "$RUN_DIR" "$1" "$(now_stamp)"; }

# Records a non-secret KEY=VALUE in runs/<ticket>/harness.env (for later tooling).
record_run_value() {
  local key="$1" value="$2" file="$RUN_DIR/harness.env"
  touch "$file"
  grep -v "^$key=" "$file" > "$file.tmp" 2>/dev/null || true
  printf '%s=%s\n' "$key" "$value" >> "$file.tmp"
  mv "$file.tmp" "$file"
}

# ---------------------------------------------------------------------------
# Platform
# ---------------------------------------------------------------------------

HARNESS_PLATFORMS_DIR="$HARNESS_SKILL_DIR/platforms"

# Prints the platform (a folder name under platforms/) of the repo at $1; without $1, of the repo this
# skill is installed in. Rules and exit codes: scripts/platform.
detect_platform() { "$HARNESS_SCRIPTS_DIR/platform" "$@"; }

# ---------------------------------------------------------------------------
# Repos
# ---------------------------------------------------------------------------

# Prints the name of the repo a checkout, worktree or git dir belongs to: the last part of its origin
# URL, else the folder name of its main checkout. The URL itself is never printed.
repo_name() {
  local dir="$1" url common
  url="$(git -C "$dir" config --get remote.origin.url 2>/dev/null || true)"
  url="${url%/}"; url="${url%.git}"; url="${url##*[/:]}"
  if [[ "$url" =~ ^[A-Za-z0-9._-]+$ ]]; then printf '%s\n' "$url"; return 0; fi
  common="$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  basename "$(dirname "$common")"
}

# Loads platforms/<platform>/repos.conf into CORE_REPO, CORE_MARKERS, SDK_BASE, CORE_BASE,
# PROTECTED_BRANCHES, TEST_APP_DIR, NEVER_STAGE and SNAPSHOTS_REPO. Keys: platforms/README.md.
load_repos_conf() {
  local platform="$1" file="$HARNESS_PLATFORMS_DIR/$1/repos.conf" key
  [[ -f "$file" ]] || die 3 "platform $platform has no repos.conf (see platforms/README.md)"
  CORE_REPO="" CORE_MARKERS="" SDK_BASE="" CORE_BASE="" PROTECTED_BRANCHES="" TEST_APP_DIR="" NEVER_STAGE="" SNAPSHOTS_REPO=""
  # shellcheck disable=SC1090
  source "$file"
  for key in SDK_BASE PROTECTED_BRANCHES TEST_APP_DIR; do
    [[ -n "${!key}" ]] || die 3 "$file does not set $key"
  done
}

# Prints the value of KEY from a ticket's meta file ($1 ticket or regression key, $2 KEY); empty when missing.
meta_value() { sed -n "s/^$2=//p" "$HARNESS_WORKTREES/$1/meta" 2>/dev/null | head -1; }
