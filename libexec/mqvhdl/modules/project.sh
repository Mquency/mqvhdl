# shellcheck shell=bash
# ─────────────────────────────────────────────
# Project configuration (.mqvhdl)
# ─────────────────────────────────────────────

std_display() {
  case "$1" in
    87) printf 'VHDL-87' ;;
    93) printf 'VHDL-93' ;;
    00) printf 'VHDL-2000' ;;
    02) printf 'VHDL-2002' ;;
    08) printf 'VHDL-2008' ;;
    19) printf 'VHDL-2019' ;;
    *)  printf '%s' "$1" ;;
  esac
}

load_config() {
  SOURCE_DIR="src"
  TESTBENCH_DIR="tb"
  STD="93"
  IEEE="standard"
  RELAXED="no"
  FEXPLICIT="no"
  WAVE_FORMAT="ghw"
  WAVE_OPEN="yes"
  WAVE_KEEP=20

  local line key value lineno=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    lineno=$((lineno + 1))
    line="${line%%#*}"                # strip comments
    line="$(trim "$line")"
    if [[ -z "$line" ]]; then continue; fi
    if [[ "$line" != *=* ]]; then
      warn "$CONFIG_FILE line $lineno: not 'key=value' — ignored"
      continue
    fi
    key="$(trim "${line%%=*}")"
    value="$(trim "${line#*=}")"
    case "$key" in
      source_dir)    SOURCE_DIR="$value" ;;
      testbench_dir) TESTBENCH_DIR="$value" ;;
      std)           STD="$value" ;;
      ieee)          IEEE="$value" ;;
      relaxed)       RELAXED="$value" ;;
      fexplicit)     FEXPLICIT="$value" ;;
      wave_format)   WAVE_FORMAT="$value" ;;
      wave_open)     WAVE_OPEN="$value" ;;
      wave_keep)     WAVE_KEEP="$value" ;;
      *)             warn "$CONFIG_FILE line $lineno: unknown key '$key' — ignored" ;;
    esac
  done < "$CONFIG_FILE"

  if [[ -z "$SOURCE_DIR" || -z "$TESTBENCH_DIR" ]]; then
    error "$CONFIG_FILE: source_dir and testbench_dir must not be empty."
    exit 1
  fi
  if [[ " $VALID_STD " != *" $STD "* ]]; then
    error "$CONFIG_FILE: invalid std '$STD'."
    hint "Valid values: $VALID_STD"
    exit 1
  fi
  if [[ " $VALID_IEEE " != *" $IEEE "* ]]; then
    error "$CONFIG_FILE: invalid ieee '$IEEE'."
    hint "Valid values: $VALID_IEEE"
    exit 1
  fi
  if [[ "$RELAXED" != "yes" && "$RELAXED" != "no" ]]; then
    error "$CONFIG_FILE: relaxed must be 'yes' or 'no'."
    exit 1
  fi
  if [[ "$FEXPLICIT" != "yes" && "$FEXPLICIT" != "no" ]]; then
    error "$CONFIG_FILE: fexplicit must be 'yes' or 'no'."
    exit 1
  fi
  if [[ " $VALID_WAVE_FORMATS " != *" $WAVE_FORMAT "* ]]; then
    error "$CONFIG_FILE: invalid wave_format '$WAVE_FORMAT'."
    hint "Valid values: $VALID_WAVE_FORMATS"
    exit 1
  fi
  if [[ "$WAVE_OPEN" != "yes" && "$WAVE_OPEN" != "no" ]]; then
    error "$CONFIG_FILE: wave_open must be 'yes' or 'no'."
    exit 1
  fi
  if [[ ! "$WAVE_KEEP" =~ ^[0-9]+$ ]]; then
    error "$CONFIG_FILE: wave_keep must be a non-negative integer."
    exit 1
  fi
}

require_project() {
  local dir="$PWD"
  while :; do
    if [[ -f "$dir/$CONFIG_FILE" ]]; then
      if [[ "$dir" != "$PWD" ]]; then
        cd "$dir"
        info "Project root: $dir"
      fi
      return 0
    fi
    if [[ "$dir" == "/" ]]; then break; fi
    dir="$(dirname "$dir")"
  done
  error "No $CONFIG_FILE found in '$PWD' or any parent directory."
  hint "Run 'mqvhdl init' to create a project."
  exit 1
}

# ─────────────────────────────────────────────
# GHDL environment
# ─────────────────────────────────────────────

GHDL_VERSION="unknown"
GHDL_FLAGS=()

detect_ghdl_version() {
  GHDL_VERSION="$(ghdl --version 2>/dev/null | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  if [[ -z "$GHDL_VERSION" ]]; then GHDL_VERSION="unknown"; fi
}

build_ghdl_flags() {
  GHDL_FLAGS=(--std="$STD" --workdir="$CACHE_GHDL")
  if [[ "$IEEE" != "standard" ]]; then
    GHDL_FLAGS+=(--ieee="$IEEE")
  fi
  if [[ "$RELAXED" == "yes" ]]; then
    GHDL_FLAGS+=(--relaxed-rules)
  fi
  if [[ "$FEXPLICIT" == "yes" ]]; then
    GHDL_FLAGS+=(-fexplicit)
  fi
}

flags_signature() {
  # Everything that changes the meaning of an analysis result.
  printf 'std=%s;ieee=%s;relaxed=%s;fexplicit=%s;ghdl=%s;mqvhdl=%s' \
    "$STD" "$IEEE" "$RELAXED" "$FEXPLICIT" "$GHDL_VERSION" "$VERSION"
}

prepare_build_env() {
  mkdir -p "$CACHE_META" "$CACHE_GHDL"
  detect_ghdl_version
  local prev=""
  if [[ -f "$CACHE_GHDLVER" ]]; then
    prev="$(sed -n '1p' "$CACHE_GHDLVER")"
  fi
  if [[ -n "$prev" && "$prev" != "$GHDL_VERSION" ]]; then
    warn "GHDL changed ('$prev' → '$GHDL_VERSION') — resetting the GHDL library cache."
    rm -rf "$CACHE_GHDL"
    mkdir -p "$CACHE_GHDL"
  fi
  printf '%s\n' "$GHDL_VERSION" > "$CACHE_GHDLVER"
}
