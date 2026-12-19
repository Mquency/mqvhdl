# shellcheck shell=bash
# v0.4.0 — professional waveform management
# ─────────────────────────────────────────────

register_waveform() {
  local tb="$1" format="$2" file="$3" stop_time="${4:-}"
  mkdir -p "$BUILD_WAVE"
  local index="$BUILD_WAVE/index.tsv" tmp="$BUILD_WAVE/index.tsv.tmp" timestamp bytes line
  timestamp="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  bytes="$(stat -c '%s' "$file" 2>/dev/null || stat -f '%z' "$file" 2>/dev/null || printf '0')"
  if [[ -f "$index" ]]; then
    awk -F '\t' -v f="$file" 'NR==1 || $4 != f' "$index" > "$tmp"
  else
    printf 'timestamp\ttestbench\tformat\tpath\tbytes\tstop_time\n' > "$tmp"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$timestamp" "$tb" "$format" "$file" "$bytes" "${stop_time:--}" >> "$tmp"
  mv "$tmp" "$index"
  if [[ "${WAVE_KEEP:-0}" =~ ^[0-9]+$ ]] && (( WAVE_KEEP > 0 )); then
    prune_waveforms_internal "$WAVE_KEEP"
  fi
}

remove_waveform_index_entry() {
  local file="$1" index="$BUILD_WAVE/index.tsv" tmp="$BUILD_WAVE/index.tsv.tmp"
  [[ -f "$index" ]] || return 0
  awk -F '\t' -v f="$file" 'NR == 1 || $4 != f' "$index" > "$tmp"
  mv "$tmp" "$index"
}

prune_waveforms_internal() {
  local keep="$1" entry file count=0
  local -a entries=()
  [[ -d "$BUILD_WAVE" ]] || return 0
  while IFS= read -r -d '' entry; do entries+=("$entry"); done < <(find "$BUILD_WAVE" -maxdepth 1 -type f \( -name '*.ghw' -o -name '*.vcd' -o -name '*.fst' \) -printf '%T@ %p\0' 2>/dev/null | sort -z -nr)
  for entry in "${entries[@]}"; do
    count=$((count + 1))
    if (( count > keep )); then
      file="${entry#* }"
      rm -f -- "$file"
      remove_waveform_index_entry "$file"
      dim "retention removed: $file"
    fi
  done
}

resolve_waveform() {
  local target="${1:-latest}" found=""
  if [[ -f "$target" ]]; then printf '%s\n' "$target"; return 0; fi
  if [[ ! -d "$BUILD_WAVE" ]]; then return 1; fi
  if [[ "$target" == "latest" || "$target" == "last" ]]; then
    found="$(find "$BUILD_WAVE" -maxdepth 1 -type f \( -name '*.ghw' -o -name '*.vcd' -o -name '*.fst' \) -printf '%T@\t%p\n' 2>/dev/null | sort -nr | head -n 1 | cut -f2-)"
  else
    local base="$(basename -- "$target")"
    if [[ "$base" == *.* ]]; then
      [[ -f "$BUILD_WAVE/$base" ]] && found="$BUILD_WAVE/$base"
    else
      found="$(find "$BUILD_WAVE" -maxdepth 1 -type f \( -name "$base.ghw" -o -name "$base.vcd" -o -name "$base.fst" \) -print -quit 2>/dev/null)"
    fi
  fi
  [[ -n "$found" && -f "$found" ]] || return 1
  printf '%s\n' "$found"
}

wave_list() {
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_wave_help; return 0; fi
  require_project
  load_config
  header "mqvhdl waveform library"
  if [[ ! -d "$BUILD_WAVE" ]]; then info "No waveform captures yet. Run 'mqvhdl run' or 'mqvhdl test'."; return 0; fi
  local found=0 file format size modified
  while IFS= read -r -d '' file; do
    found=1
    format="${file##*.}"
    size="$(du -h "$file" 2>/dev/null | cut -f1)"
    modified="$(date -r "$file" '+%Y-%m-%d %H:%M' 2>/dev/null || printf 'unknown')"
    printf '  %s●%s %-5s %-24s %8s  %s\n' "$CYAN" "$RESET" "${format^^}" "$(basename -- "$file")" "$size" "$modified"
  done < <(find "$BUILD_WAVE" -maxdepth 1 -type f \( -name '*.ghw' -o -name '*.vcd' -o -name '*.fst' \) -print0 | sort -z)
  if (( found == 0 )); then info "No waveform captures yet."; fi
  echo
  printf '%sGTKWave sessions%s\n' "$CYAN$BOLD" "$RESET"
  if [[ -d "$BUILD_WAVE_SESSIONS" ]]; then
    local session
    while IFS= read -r -d '' session; do
      printf '  %s↳%s %s\n' "$DIM" "$RESET" "${session#"$BUILD_WAVE_SESSIONS"/}"
    done < <(find "$BUILD_WAVE_SESSIONS" -type f -name '*.gtkw' -print0 | sort -z)
  else
    dim "No saved GTKWave sessions."
  fi
  echo
  printf '%sGHDL signal profiles%s\n' "$CYAN$BOLD" "$RESET"
  if [[ -d "$BUILD_WAVE_OPTIONS" ]]; then
    local opt
    while IFS= read -r -d '' opt; do printf '  %s↳%s %s\n' "$DIM" "$RESET" "${opt#"$BUILD_WAVE_OPTIONS"/}"; done < <(find "$BUILD_WAVE_OPTIONS" -maxdepth 1 -type f -name '*.opt' -print0 | sort -z)
  else dim "No signal profiles yet."; fi
}

wave_open() {
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_wave_help; return 0; fi
  local target="${1:-latest}" session="" wavefile
  shift || true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --session) [[ -n "${2:-}" ]] || { error "Missing session name"; exit 1; }; session="$2"; shift 2 ;;
      -h|--help) show_wave_help; return 0 ;;
      *) error "Unknown wave open option: $1"; exit 1 ;;
    esac
  done
  require_project
  require_command gtkwave
  wavefile="$(resolve_waveform "$target")" || { error "Waveform not found: $target"; hint "Run 'mqvhdl wave list' to see captures."; exit 1; }
  if [[ -n "$session" ]]; then
    [[ "$session" == *.gtkw ]] || session="$session.gtkw"
    [[ -f "$session" ]] || session="$BUILD_WAVE_SESSIONS/$session"
    [[ -f "$session" ]] || { error "GTKWave session not found: $session"; exit 1; }
    gtkwave "$wavefile" "$session" >/dev/null 2>&1 &
  else
    local auto="$BUILD_WAVE_SESSIONS/$(basename "${wavefile%.*}").gtkw"
    if [[ -f "$auto" ]]; then gtkwave "$wavefile" "$auto" >/dev/null 2>&1 &
    else gtkwave "$wavefile" >/dev/null 2>&1 & fi
  fi
  disown 2>/dev/null || true
  success "GTKWave opened: $wavefile"
}

wave_compare() {
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_wave_help; return 0; fi
  local left_target="${1:-}" right_target="${2:-}" separate=false
  [[ -n "$left_target" && -n "$right_target" ]] || { error "Usage: mqvhdl wave compare <wave-a> <wave-b> [--separate]"; exit 1; }
  shift 2
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --separate|--split) separate=true; shift ;;
      -h|--help) show_wave_help; return 0 ;;
      *) error "Unknown compare option: $1"; exit 1 ;;
    esac
  done
  require_project
  require_command twinwave
  if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
    error "No graphical display detected; TwinWave needs a desktop session."
    exit 1
  fi
  local left right left_session right_session separator="+"
  left="$(resolve_waveform "$left_target")" || { error "Waveform not found: $left_target"; exit 1; }
  right="$(resolve_waveform "$right_target")" || { error "Waveform not found: $right_target"; exit 1; }
  [[ "$(readlink -f "$left")" != "$(readlink -f "$right")" ]] || { error "Choose two different waveform captures."; exit 1; }
  [[ "$separate" == true ]] && separator="++"
  left_session="$BUILD_WAVE_SESSIONS/$(basename "${left%.*}").gtkw"
  right_session="$BUILD_WAVE_SESSIONS/$(basename "${right%.*}").gtkw"
  local -a compare_args=("$left")
  [[ ! -f "$left_session" ]] || compare_args+=("$left_session")
  compare_args+=("$separator" "$right")
  [[ ! -f "$right_session" ]] || compare_args+=("$right_session")
  info "Comparing $(basename "$left") ↔ $(basename "$right")"
  twinwave "${compare_args[@]}" >/dev/null 2>&1 &
  disown 2>/dev/null || true
  success "TwinWave comparison launched (time markers and horizontal zoom are synchronized)."
}

wave_session() {
  local action="${1:-list}"; shift || true
  if [[ "$action" == -h || "$action" == --help || "$action" == help || "${1:-}" == -h || "${1:-}" == --help ]]; then show_wave_help; return 0; fi
  require_project
  load_config
  mkdir -p "$BUILD_WAVE_SESSIONS"
  case "$action" in
    list|ls)
      header "mqvhdl GTKWave sessions"
      local session
      while IFS= read -r -d '' session; do printf '  %s•%s %s\n' "$GREEN" "$RESET" "${session#"$BUILD_WAVE_SESSIONS"/}"; done < <(find "$BUILD_WAVE_SESSIONS" -type f -name '*.gtkw' -print0 | sort -z)
      ;;
    create|new)
      local target="latest" name="" force=false
      if [[ $# -gt 0 && "$1" != --* ]]; then target="$1"; shift; fi
      local -a signals=()
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --name) [[ -n "${2:-}" ]] || { error "Missing session name"; exit 1; }; name="$2"; shift 2 ;;
          --signal) [[ -n "${2:-}" ]] || { error "Missing signal path"; exit 1; }; signals+=("$2"); shift 2 ;;
          --force) force=true; shift ;;
          -h|--help) show_wave_help; return 0 ;;
          *) error "Unknown session option: $1"; exit 1 ;;
        esac
      done
      local wavefile
      wavefile="$(resolve_waveform "$target")" || { error "Waveform not found: $target"; exit 1; }
      [[ -n "$name" ]] || name="$(basename "${wavefile%.*}")"
      name="${name%.gtkw}"
      if [[ ! "$name" =~ ^[A-Za-z0-9_.-]+$ ]]; then error "Invalid session name: $name"; exit 1; fi
      local session_file="$BUILD_WAVE_SESSIONS/$name.gtkw"
      if [[ -e "$session_file" && "$force" != true ]]; then error "Session already exists: $session_file"; hint "Use --force to replace it."; exit 1; fi
      local abs_wave abs_session mtime bytes signal
      abs_wave="$(readlink -f "$wavefile")"; abs_session="$(readlink -m "$session_file")"
      mtime="$(date -r "$wavefile" '+%a %b %d %H:%M:%S %Y' 2>/dev/null || true)"
      bytes="$(stat -c '%s' "$wavefile" 2>/dev/null || printf '0')"
      {
        printf '[*]\n[*] GTKWave session generated by mqvhdl %s\n[*]\n' "$VERSION"
        printf '[dumpfile] "%s"\n' "$abs_wave"
        printf '[dumpfile_mtime] "%s"\n' "$mtime"
        printf '[dumpfile_size] %s\n' "$bytes"
        printf '[savefile] "%s"\n' "$abs_session"
        printf '[timestart] 0\n[size] 1280 800\n[pos] -1 -1\n'
        printf '*-1.000000 0 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1\n'
        printf '[sst_width] 250\n[signals_width] 220\n[sst_expanded] 1\n'
        if (( ${#signals[@]} > 0 )); then
          for signal in "${signals[@]}"; do
            if [[ ! "$signal" =~ ^[A-Za-z0-9_./:+-]+(\[[0-9:]+\])?$ ]]; then error "Invalid GTKWave signal name (use e.g. tb.dut.clk or tb.dut.data[7:0]): $signal"; exit 1; fi
            if [[ "$signal" =~ \[[0-9]+:[0-9]+\]$ ]]; then printf '@22\n'; else printf '@28\n'; fi
            printf '%s\n' "$signal"
          done
        fi
        printf '[pattern_trace] 1\n[pattern_trace] 0\n'
      } > "$session_file"
      success "Created GTKWave session: $session_file"
      if (( ${#signals[@]} == 0 )); then dim "Open it in GTKWave, add signals, then use File → Write Save File to persist your full layout."; fi
      ;;
    remove|rm)
      local name="${1:-}"
      [[ -n "$name" ]] || { error "Usage: mqvhdl wave session remove <name>"; exit 1; }
      [[ "$name" =~ ^[A-Za-z0-9_.-]+$ ]] || { error "Invalid session name: $name"; exit 1; }
      [[ "$name" == *.gtkw ]] || name="$name.gtkw"
      local path="$BUILD_WAVE_SESSIONS/$name"
      [[ -f "$path" ]] || { error "Session not found: $path"; exit 1; }
      rm -f -- "$path"; success "Removed session: $path"
      ;;
    *) error "Unknown session action: $action"; show_wave_help; exit 1 ;;
  esac
}

wave_options() {
  local tb="" action="show"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --edit) action="edit"; shift ;;
      --reset) action="reset"; shift ;;
      -h|--help) show_wave_help; return 0 ;;
      *) if [[ -z "$tb" ]]; then tb="$1"; shift; else error "Unexpected argument: $1"; exit 1; fi ;;
    esac
  done
  require_project
  load_config
  [[ -n "$tb" ]] || { error "Usage: mqvhdl wave options <testbench> [--edit|--reset]"; exit 1; }
  mkdir -p "$BUILD_WAVE_OPTIONS"
  local file="$BUILD_WAVE_OPTIONS/$tb.opt"
  if [[ "$action" == reset ]]; then
    rm -f -- "$file"
    success "Signal profile reset. The next run will discover all signals again."
    return 0
  fi
  if [[ ! -f "$file" ]]; then error "No signal profile exists for '$tb'. Run it once first."; exit 1; fi
  if [[ "$action" == edit ]]; then
    local -a editor_cmd=()
    read -r -a editor_cmd <<< "${EDITOR:-nano}"
    "${editor_cmd[@]}" "$file"
  else
    header "GHDL waveform signal profile: $tb"
    cat "$file"
    echo
    dim "Edit this file to select signals. GHDL supports hierarchical wildcard paths; see 'mqvhdl wave help'."
  fi
}

wave_prune() {
  local keep="" confirm=false
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --keep) [[ "${2:-}" =~ ^[0-9]+$ ]] || { error "--keep requires a non-negative integer"; exit 1; }; keep="$2"; shift 2 ;;
      --yes|-y) confirm=true; shift ;;
      -h|--help) show_wave_help; return 0 ;;
      *) error "Unknown prune option: $1"; exit 1 ;;
    esac
  done
  require_project
  load_config
  [[ -n "$keep" ]] || keep="$WAVE_KEEP"
  local -a entries=()
  while IFS= read -r -d '' entry; do entries+=("$entry"); done < <(find "$BUILD_WAVE" -maxdepth 1 -type f \( -name '*.ghw' -o -name '*.vcd' -o -name '*.fst' \) -printf '%T@ %p\0' 2>/dev/null | sort -z -nr)
  local count=${#entries[@]} i=0 entry file
  header "mqvhdl waveform retention"
  info "Captures: $count | Keep: $keep"
  for entry in "${entries[@]}"; do
    i=$((i+1)); file="${entry#* }"
    if (( i > keep )); then
      if [[ "$confirm" == true ]]; then rm -f -- "$file"; remove_waveform_index_entry "$file"; success "Removed $file"
      else warn "Would remove: $file"; fi
    fi
  done
  if [[ "$confirm" != true && $count -gt $keep ]]; then hint "This was a dry run. Add --yes to remove the listed captures."; fi
}

wave_info() {
  if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then show_wave_help; return 0; fi
  local target="${1:-latest}" file
  require_project
  file="$(resolve_waveform "$target")" || { error "Waveform not found: $target"; exit 1; }
  header "waveform information"
  info "File       : $file"
  info "Format     : ${file##*.}"
  info "Size       : $(du -h "$file" | cut -f1)"
  info "Modified   : $(date -r "$file" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown')"
  info "SHA-256    : $(hash_file "$file")"
  local base="$(basename "${file%.*}")"
  [[ ! -f "$BUILD_WAVE_SESSIONS/$base.gtkw" ]] || info "GTKWave    : $BUILD_WAVE_SESSIONS/$base.gtkw"
  [[ ! -f "$BUILD_WAVE_OPTIONS/$base.opt" ]] || info "GHDL opts  : $BUILD_WAVE_OPTIONS/$base.opt"
}

wave_command() {
  local action="${1:-help}"
  [[ $# -eq 0 ]] || shift
  case "$action" in
    list|ls) wave_list "$@" ;;
    open|view) wave_open "$@" ;;
    info) wave_info "$@" ;;
    compare|diff) wave_compare "$@" ;;
    session|sessions) wave_session "$@" ;;
    options|signals) wave_options "$@" ;;
    prune|clean) wave_prune "$@" ;;
    help|-h|--help) show_wave_help ;;
    *) error "Unknown wave action: $action"; show_wave_help; exit 1 ;;
  esac
}


# ─────────────────────────────────────────────
# clean
# ─────────────────────────────────────────────

clean_project() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help)
        cat <<'HELP'
Usage: mqvhdl clean [--help]

Remove the mqvhdl build cache, generated outputs, lock file, and stray
GHDL analysis/object files and waveform captures in the current project.
HELP
        return 0
        ;;
      *) error "Unknown clean option: $1"; exit 1 ;;
    esac
  done

  header "mqvhdl clean"
  if [[ ! -f "$CONFIG_FILE" ]]; then
    warn "No $CONFIG_FILE in current directory — cleaning here anyway."
  fi

  if [[ -d "$CACHE_DIR" ]]; then rm -rf "$CACHE_DIR"; success "Removed cache:   $CACHE_DIR/"; fi
  if [[ -d "$BUILD_DIR" ]]; then rm -rf "$BUILD_DIR"; success "Removed outputs: $BUILD_DIR/"; fi
  if [[ -f "$LOCK_FILE" ]]; then rm -f "$LOCK_FILE"; success "Removed lock:    $LOCK_FILE"; fi

  local f removed=0
  while IFS= read -r f; do
    if [[ -z "$f" ]]; then continue; fi
    rm -f "$f"
    removed=$((removed + 1))
    dim "removed stray: $f"
  done < <(find . \( -name .git -o -name "$CACHE_DIR" -o -name "$BUILD_DIR" \) -prune -o \
             -type f \( -name '*.cf' -o -name '*.o' -o -name '*.ghw' \
             -o -name '*.vcd' -o -name '*.fst' -o -name '*.gtkw' \) -print 2>/dev/null)

  if (( removed == 0 )) && [[ ! -d "$CACHE_DIR" && ! -d "$BUILD_DIR" && ! -f "$LOCK_FILE" ]]; then
    info "Nothing to clean."
  fi
  success "Clean complete."
}

# ─────────────────────────────────────────────
