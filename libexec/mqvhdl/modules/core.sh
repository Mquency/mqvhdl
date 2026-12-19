# shellcheck shell=bash
# ─────────────────────────────────────────────
# Colors (disabled on non-tty / NO_COLOR)
# ─────────────────────────────────────────────

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'
  BLUE=$'\033[0;34m'; CYAN=$'\033[0;36m'
  BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'
else
  RED=""; GREEN=""; YELLOW=""; BLUE=""; CYAN=""; BOLD=""; DIM=""; RESET=""
fi

info()    { printf '%s\n' "${BLUE}→${RESET} $*"; }
success() { printf '%s\n' "${GREEN}✓${RESET} $*"; }
warn()    { printf '%s\n' "${YELLOW}!${RESET} $*" >&2; }
error()   { printf '%s\n' "${RED}✗${RESET} $*" >&2; }
hint()    { printf '%s\n' "${DIM}  $*${RESET}" >&2; }
dim()     { printf '%s\n' "${DIM}  • $*${RESET}"; }

header() {
  printf '\n%s%s%s\n' "$CYAN$BOLD" "$1" "$RESET"
  printf '%s%s%s\n' "$DIM" "────────────────────────────────────────" "$RESET"
}

# ─────────────────────────────────────────────
# General helpers
# ─────────────────────────────────────────────

command_exists() { command -v "$1" >/dev/null 2>&1; }

require_command() {
  if ! command_exists "$1"; then
    error "Required command not found: $1"
    exit 1
  fi
}

require_bash() {
  if (( BASH_VERSINFO[0] < 4 || ( BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2 ) )); then
    error "mqvhdl requires bash >= 4.2 (found: $BASH_VERSION)"
    exit 1
  fi
}

setup_hash() {
  if command_exists sha256sum; then
    HASH_TOOL="sha256sum"
  elif command_exists shasum; then
    HASH_TOOL="shasum"
  else
    error "Neither 'sha256sum' nor 'shasum' found (needed for the cache)."
    exit 1
  fi
}

hash_file() {
  local result
  case "$HASH_TOOL" in
    sha256sum) result="$(sha256sum "$1")" ;;
    shasum)    result="$(shasum -a 256 "$1")" ;;
  esac
  printf '%s\n' "${result%% *}"
}

hash_stdin() {
  local result
  case "$HASH_TOOL" in
    sha256sum) result="$(sha256sum)" ;;
    shasum)    result="$(shasum -a 256)" ;;
  esac
  printf '%s\n' "${result%% *}"
}

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# ─────────────────────────────────────────────
# Timing  (the "completed in 1.87s" line)
# ─────────────────────────────────────────────

TIMER_START_NS=0
TIMER_ENABLED=0
COMMAND_NAME=""

now_ns() {
  local t=""
  if [[ -n "${EPOCHREALTIME:-}" ]]; then
    local r="$EPOCHREALTIME"      # seconds.microseconds (bash >= 5)
    t="${r/./}000"                # → nanoseconds
  else
    t="$(date +%s%N 2>/dev/null)"
  fi
  if [[ ! "$t" =~ ^[0-9]+$ ]]; then
    t=$(( ${SECONDS:-0} * 1000000000 ))
  fi
  printf '%s\n' "$t"
}

fmt_duration() {
  LC_ALL=C awk -v ns="$1" 'BEGIN {
    if      (ns >= 1000000000) printf "%.2fs", ns / 1000000000
    else if (ns >= 1000000)    printf "%dms",  ns / 1000000
    else if (ns >= 1000)       printf "%dµs", ns / 1000
    else                       printf "%dns",  ns
  }'
}

start_timer() {
  TIMER_START_NS="$(now_ns)"
  TIMER_ENABLED=1
}

finish_timer() {
  local code="$1"
  if (( TIMER_ENABLED == 0 )); then return 0; fi
  local end diff t
  end="$(now_ns)"
  diff=$(( end - TIMER_START_NS ))
  if (( diff < 0 )); then diff=0; fi
  t="$(fmt_duration "$diff")"
  if (( code == 0 )); then
    printf '%s\n' "${GREEN}✓${RESET} ${BOLD}${COMMAND_NAME}${RESET} completed in ${BOLD}${t}${RESET}"
  else
    printf '%s\n' "${RED}✗${RESET} ${BOLD}${COMMAND_NAME}${RESET} failed in ${BOLD}${t}${RESET}" >&2
    case "$COMMAND_NAME" in
      build|run) hint "Fix the errors reported above and try again." ;;
    esac
  fi
}

# ─────────────────────────────────────────────
# Instance lock (guards the GHDL library)
# ─────────────────────────────────────────────

INSTANCE_LOCKED=0

acquire_instance_lock() {
  mkdir -p "$CACHE_DIR"
  if [[ -f "$CACHE_LOCK" ]]; then
    local pid
    pid="$(cat "$CACHE_LOCK" 2>/dev/null || true)"
    if [[ -n "$pid" && "$pid" != "$$" ]] && kill -0 "$pid" 2>/dev/null; then
      error "Another mqvhdl instance is running (pid $pid)."
      hint "If this is wrong, remove '$CACHE_LOCK' and retry."
      exit 1
    fi
    rm -f "$CACHE_LOCK"
  fi
  printf '%s\n' "$$" > "$CACHE_LOCK"
  INSTANCE_LOCKED=1
}

release_instance_lock() {
  if (( INSTANCE_LOCKED )); then
    rm -f "$CACHE_LOCK"
    INSTANCE_LOCKED=0
  fi
}
