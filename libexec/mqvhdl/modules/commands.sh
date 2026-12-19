# shellcheck shell=bash
# ─────────────────────────────────────────────
# init
# ─────────────────────────────────────────────

init_project() {
  local source_dir="src" testbench_dir="tb" std="93"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -s|--source-dir)
        if [[ -z "${2:-}" ]]; then error "Missing value for $1"; exit 1; fi
        source_dir="$2"; shift 2 ;;
      -t|--testbench-dir)
        if [[ -z "${2:-}" ]]; then error "Missing value for $1"; exit 1; fi
        testbench_dir="$2"; shift 2 ;;
      --std)
        if [[ -z "${2:-}" ]]; then error "Missing value for $1"; exit 1; fi
        std="$2"; shift 2 ;;
      -h|--help) show_init_help; exit 0 ;;
      *) error "Unknown init option: $1"; exit 1 ;;
    esac
  done

  if [[ " $VALID_STD " != *" $std "* ]]; then
    error "Invalid --std value: $std"
    hint "Valid values: $VALID_STD"
    exit 1
  fi

  if [[ -e "$CONFIG_FILE" ]]; then
    error "$CONFIG_FILE already exists."
    hint "Edit it to reconfigure, or remove it to re-initialize."
    exit 1
  fi

  mkdir -p "$source_dir" "$testbench_dir"

  cat > "$CONFIG_FILE" <<CONFIG
# mqvhdl project configuration — see 'mqvhdl help'

# Directories (relative to the project root)
source_dir=$source_dir
testbench_dir=$testbench_dir

# VHDL standard: $VALID_STD
# Changing this invalidates the whole build cache.
std=$std

# IEEE library: standard | synopsys
# 'synopsys' adds --ieee=synopsys (std_logic_arith, std_logic_unsigned, ...)
ieee=standard

# Relax LRM rules (--relaxed-rules): yes | no
relaxed=no

# Give priority to explicit component binding (-fexplicit): yes | no
fexplicit=no

# Waveform output: ghw (full VHDL types), vcd, or fst (compact)
wave_format=ghw

# Open GTKWave automatically after a simulation: yes | no
wave_open=yes

# Keep the newest N waveform captures (0 disables automatic pruning)
wave_keep=20
CONFIG

  success "Project initialized."
  echo
  printf '  %s\n' "$CONFIG_FILE"
  printf '  %s/         ← VHDL sources\n' "$source_dir"
  printf '  %s/         ← testbenches\n' "$testbench_dir"
  echo
  info "Cache (${CACHE_DIR}/) and outputs (${BUILD_DIR}/) appear on first build."
  info "Next: add VHDL files, then run 'mqvhdl build'."
}

# ─────────────────────────────────────────────
# list
# ─────────────────────────────────────────────

show_entity_list() {
  local found=false
  local f t defs=""
  for f in "$@"; do
    for t in ${FILE_DEFS[$f]:-}; do
      case "$t" in
        entity:*)
          found=true
          printf '  %s•%s %s%s%s\n' "$GREEN" "$RESET" "$BOLD" "${t#entity:}" "$RESET"
          printf '      %s%s%s\n' "$DIM" "$f" "$RESET"
          ;;
        package:*)  defs+="${t#package:} (package)  " ;;
        pkgbody:*)  defs+="${t#pkgbody:} (package body)  " ;;
        config:*)   defs+="${t#config:} (configuration)  " ;;
        context:*)  defs+="${t#context:} (context)  " ;;
      esac
    done
  done
  if [[ "$found" == false ]]; then
    printf '  %s(none found)%s\n' "$DIM" "$RESET"
  fi
  if [[ -n "$defs" ]]; then
    printf '  %sother definitions: %s%s\n' "$DIM" "$defs" "$RESET"
  fi
}

list_project() {
  local arg
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help)
        cat <<'HELP'
Usage: mqvhdl list [--help]

Show the project configuration, discovered design units, cache status,
and the dependency closure of each testbench.
HELP
        return 0
        ;;
      *) error "Unknown list option: $1"; exit 1 ;;
    esac
  done

  require_project
  load_config
  scan_project
  collect_tb_entities

  header "mqvhdl project"
  info "Sources       : ${SOURCE_DIR}/"
  info "Testbenches   : ${TESTBENCH_DIR}/"
  info "Standard      : $(std_display "$STD")"
  info "Waveforms     : $WAVE_FORMAT (auto-open: $WAVE_OPEN, retention: $WAVE_KEEP)"
  if [[ -d "$CACHE_DIR" ]]; then
    local n=0
    if [[ -f "$CACHE_INDEX" ]]; then
      n="$(grep -c -v -e '^#' -e '^$' "$CACHE_INDEX" || true)"
    fi
    info "Cache         : ${CACHE_DIR}/ (${n} file(s) cached)"
  else
    info "Cache         : (empty — run 'mqvhdl build')"
  fi

  echo
  printf '%sSource entities%s\n' "$CYAN$BOLD" "$RESET"
  show_entity_list "${SOURCE_FILES[@]}"

  echo
  printf '%sTestbench entities%s\n' "$CYAN$BOLD" "$RESET"
  show_entity_list "${TB_FILES[@]}"

  if (( ${#TB_ENTITIES[@]} > 0 )); then
    echo
    printf '%sTestbench dependency closures%s\n' "$CYAN$BOLD" "$RESET"
    local tb f dep_list n
    for tb in "${TB_ENTITIES[@]}"; do
      f="${ENT_FILE[$tb]:-}"
      if [[ -z "$f" ]]; then continue; fi
      reset_graph
      visit_file "$f"
      n=${#POST_ORDER[@]}
      dep_list="$(printf '%s\n' "${POST_ORDER[@]}" | LC_ALL=C sort | grep -v -x -F "$f" | paste -sd, -)"
      printf '  %s•%s %s%s%s %s— %d file(s)%s\n' \
        "$GREEN" "$RESET" "$BOLD" "$tb" "$RESET" "$DIM" "$(( n - 1 ))" "$RESET"
      if [[ -n "$dep_list" ]]; then
        printf '      %s%s%s\n' "$DIM" "$dep_list" "$RESET"
      fi
    done
  fi
  echo
}

# ─────────────────────────────────────────────
# build
# ─────────────────────────────────────────────

build_project() {
  local analyze_only=false elaborate=false use_all=false testbench=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -a|--analyze) analyze_only=true; shift ;;
      -e|--elaborate) elaborate=true; shift ;;
      -t|--tb)
        if [[ -z "${2:-}" ]]; then error "Missing testbench entity for $1"; exit 1; fi
        testbench="$2"; shift 2 ;;
      --all) use_all=true; shift ;;
      -h|--help) show_build_help; exit 0 ;;
      *) error "Unknown build option: $1"; exit 1 ;;
    esac
  done

  if [[ "$analyze_only" == true && "$elaborate" == true ]]; then
    error "--analyze and --elaborate are mutually exclusive."
    exit 1
  fi
  if [[ "$use_all" == true && -n "$testbench" ]]; then
    error "--all cannot be combined with --tb."
    exit 1
  fi

  require_project
  require_command ghdl
  load_config
  prepare_build_env
  build_ghdl_flags
  acquire_instance_lock

  scan_project
  collect_tb_entities

  header "mqvhdl build"
  info "Standard      : $(std_display "$STD")"
  info "Sources       : ${SOURCE_DIR}/"
  info "Testbenches   : ${TESTBENCH_DIR}/"

  load_cache_index
  prune_cache_index
  reset_graph
  SELECTED_TB=""

  if [[ "$use_all" == true ]]; then
    info "Scope         : all VHDL files (--all)"
    local f
    for f in "${SOURCE_FILES[@]}"; do visit_file "$f"; done
    for f in "${TB_FILES[@]}"; do visit_file "$f"; done
  else
    local roots=() tb tb_file
    if [[ -n "$testbench" ]]; then
      select_testbench "$testbench"
      roots=("$SELECTED_TB")
    elif [[ "$elaborate" == true ]]; then
      select_testbench ""
      roots=("$SELECTED_TB")
    else
      if (( ${#TB_ENTITIES[@]} == 0 )); then
        error "No testbench entities found in ${TESTBENCH_DIR}/."
        hint "mqvhdl builds only what testbenches need."
        hint "Add a testbench, or use 'mqvhdl build --all' to analyze everything."
        exit 1
      fi
      roots=("${TB_ENTITIES[@]}")
    fi

    if (( ${#roots[@]} == 1 )); then
      info "Root          : ${roots[0]}"
    else
      info "Roots         : ${#roots[@]} testbenches"
    fi

    for tb in "${roots[@]}"; do
      tb_file="${ENT_FILE[$tb]:-}"
      if [[ -z "$tb_file" ]]; then
        error "Cannot locate file for testbench entity: $tb"
        exit 1
      fi
      visit_file "$tb_file"
    done
  fi

  echo
  info "Dependency closure: ${#POST_ORDER[@]} file(s)"
  analyze_closure
  write_lock_file

  if [[ "$elaborate" == true ]]; then
    if [[ -z "$SELECTED_TB" ]]; then
      select_testbench ""
    fi
    elaborate_testbench "$SELECTED_TB"
  fi
}

# ─────────────────────────────────────────────
# run
# ─────────────────────────────────────────────

run_simulation() {
  local testbench="" output="" generate_wave=true open_wave="" format="" stop_time="" wave_opt=true assert_level=""
  local -a generic_opts=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -t|--tb)
        if [[ -z "${2:-}" ]]; then error "Missing testbench entity for $1"; exit 1; fi
        testbench="$2"; shift 2 ;;
      -o|--output)
        if [[ -z "${2:-}" ]]; then error "Missing waveform name for $1"; exit 1; fi
        output="$2"; shift 2 ;;
      -g|--ghw) format="ghw"; shift ;;
      --format)
        if [[ -z "${2:-}" ]]; then error "Missing waveform format for $1"; exit 1; fi
        format="$2"; shift 2 ;;
      --stop-time)
        if [[ -z "${2:-}" ]]; then error "Missing simulation time for $1"; exit 1; fi
        stop_time="$2"; shift 2 ;;
      --generic)
        if [[ -z "${2:-}" || "$2" != *=* ]]; then error "--generic requires NAME=VALUE"; exit 1; fi
        generic_opts+=("-g$2"); shift 2 ;;
      --assert-level)
        [[ -n "${2:-}" ]] || { error "Missing assertion level"; exit 1; }
        assert_level="$2"; shift 2 ;;
      --no-wave) generate_wave=false; shift ;;
      --no-open) open_wave="no"; shift ;;
      --open) open_wave="yes"; shift ;;
      --no-wave-opt) wave_opt=false; shift ;;
      -h|--help) show_run_help; exit 0 ;;
      *) error "Unknown run option: $1"; exit 1 ;;
    esac
  done

  require_project
  require_command ghdl
  load_config
  [[ -n "$format" ]] || format="$WAVE_FORMAT"
  [[ -n "$open_wave" ]] || open_wave="$WAVE_OPEN"
  if [[ -n "$assert_level" && " note warning error failure none " != *" $assert_level "* ]]; then
    error "Invalid assertion level: $assert_level"
    hint "Valid values: note, warning, error, failure, none"
    exit 1
  fi
  if [[ " $VALID_WAVE_FORMATS " != *" $format "* ]]; then
    error "Unsupported waveform format: $format"
    hint "Choose one of: $VALID_WAVE_FORMATS"
    exit 1
  fi
  if [[ "$generate_wave" == true && "$open_wave" == yes && -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    require_command gtkwave
  fi

  prepare_build_env
  build_ghdl_flags
  acquire_instance_lock
  scan_project
  collect_tb_entities

  header "mqvhdl run"
  select_testbench "$testbench"
  info "Standard      : $(std_display "$STD")"
  load_cache_index
  prune_cache_index
  reset_graph

  local tb_file
  tb_file="${ENT_FILE[$SELECTED_TB]:-}"
  if [[ -z "$tb_file" ]]; then
    error "Cannot locate file for testbench entity: $SELECTED_TB"
    exit 1
  fi
  if [[ -z "$stop_time" ]]; then
    stop_time="$(sed -nE 's/^[[:space:]]*--[[:space:]]*mqvhdl:stop-time=([^[:space:]]+).*/\1/p' "$tb_file" | head -n 1)"
  fi

  visit_file "$tb_file"
  local n_deps=$(( ${#POST_ORDER[@]} - 1 ))
  if (( n_deps < 0 )); then n_deps=0; fi
  info "Dependencies  : ${n_deps} file(s)"
  [[ -z "$stop_time" ]] || info "Stop time     : $stop_time"
  echo
  if ! analyze_closure; then return 1; fi
  write_lock_file
  if ! elaborate_testbench "$SELECTED_TB"; then return 1; fi

  local wavefile="" wave_stem="$SELECTED_TB"
  if [[ -n "$output" ]]; then
    wave_stem="$(basename -- "$output")"
    wave_stem="${wave_stem%.*}"
  fi
  wave_stem="$(printf '%s' "$wave_stem" | tr -cs '[:alnum:]_.-' '_')"
  if [[ "$generate_wave" == true ]]; then
    mkdir -p "$BUILD_WAVE" "$BUILD_WAVE_OPTIONS"
    wavefile="$BUILD_WAVE/${wave_stem}.${format}"
  fi

  local -a run_opts=()
  if [[ -n "$wavefile" ]]; then
    case "$format" in
      ghw) run_opts+=("--wave=$wavefile") ;;
      vcd) run_opts+=("--vcd=$wavefile") ;;
      fst) run_opts+=("--fst=$wavefile") ;;
    esac
    if [[ "$wave_opt" == true ]]; then
      local opt_file="$BUILD_WAVE_OPTIONS/${SELECTED_TB}.opt"
      if [[ -f "$opt_file" ]]; then
        run_opts+=("--read-wave-opt=$opt_file")
        dim "wave signal profile: $opt_file"
      else
        run_opts+=("--write-wave-opt=$opt_file")
        dim "capturing initial signal profile: $opt_file"
      fi
    fi
  fi
  [[ -z "$stop_time" ]] || run_opts+=("--stop-time=$stop_time")
  [[ -z "$assert_level" ]] || run_opts+=("--assert-level=$assert_level")
  run_opts+=("${generic_opts[@]}")

  echo
  info "Running simulation: ${BOLD}$SELECTED_TB${RESET}"
  local sim_code=0
  if [[ -n "$ELAB_BIN" && -x "$ELAB_BIN" ]]; then
    if "$ELAB_BIN" "${run_opts[@]}"; then sim_code=0; else sim_code=$?; fi
  else
    if ghdl -r "${GHDL_FLAGS[@]}" "$SELECTED_TB" "${run_opts[@]}"; then sim_code=0; else sim_code=$?; fi
  fi
  if (( sim_code != 0 )); then
    error "Simulation failed (exit code $sim_code)."
    [[ -z "$wavefile" || ! -f "$wavefile" ]] || warn "Partial waveform retained: $wavefile"
    return "$sim_code"
  fi

  if [[ -n "$wavefile" ]]; then
    echo
    success "Waveform: ${BOLD}$wavefile${RESET}"
    register_waveform "$SELECTED_TB" "$format" "$wavefile" "$stop_time"
    if [[ "$open_wave" == yes ]]; then
      if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        warn "No graphical display detected — skipping GTKWave launch."
      else
        info "Opening GTKWave..."
        local session="$BUILD_WAVE_SESSIONS/${wave_stem}.gtkw"
        if [[ -f "$session" ]]; then
          gtkwave "$wavefile" "$session" >/dev/null 2>&1 &
        else
          gtkwave "$wavefile" >/dev/null 2>&1 &
        fi
        disown 2>/dev/null || true
        success "GTKWave started."
      fi
    else
      dim "GTKWave launch skipped (--no-open / wave_open=no)."
    fi
  else
    echo
    success "Simulation complete (waveform disabled)."
  fi
}
