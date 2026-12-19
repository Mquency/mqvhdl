# shellcheck shell=bash
# ─────────────────────────────────────────────
# Cache (.mqvhdl_modules/meta/index)
#
# One record per analyzed file:
#   file|content_sha|flag_signature|deps|dep_hashes_at_build_time
#
# A file is reused only if its content, the flag signature, its
# resolved dependency list AND the current content hashes of all its
# dependencies all match. That makes invalidation transitive and also
# catches option changes (std/ieee/...) and GHDL updates.
# ─────────────────────────────────────────────

declare -A C_SHA C_SIG C_DEPS C_DEPH
declare -A SHA_NOW

load_cache_index() {
  unset C_SHA C_SIG C_DEPS C_DEPH
  declare -gA C_SHA C_SIG C_DEPS C_DEPH
  if [[ ! -f "$CACHE_INDEX" ]]; then return 0; fi
  local f sha sig deps deph
  while IFS='|' read -r f sha sig deps deph; do
    if [[ -z "$f" || "$f" == "#"* ]]; then continue; fi
    C_SHA["$f"]="$sha"
    C_SIG["$f"]="$sig"
    C_DEPS["$f"]="$deps"
    C_DEPH["$f"]="$deph"
  done < "$CACHE_INDEX"
}

prune_cache_index() {
  local file
  for file in "${!C_SHA[@]}"; do
    if [[ ! -f "$file" ]]; then
      unset "C_SHA[$file]" "C_SIG[$file]" "C_DEPS[$file]" "C_DEPH[$file]"
    fi
  done
}

deps_to_index() {
  if [[ -z "$1" ]]; then printf ''; return 0; fi
  printf '%s' "$1" | paste -sd, -
}

dep_hashes_string() {
  local d out=""
  while IFS= read -r d; do
    if [[ -z "$d" ]]; then continue; fi
    if [[ -n "${SHA_NOW[$d]:-}" ]]; then
      out+="${SHA_NOW[$d]}"
    else
      out+="$(hash_file "$d")"
    fi
    out+=","
  done <<<"$1"
  printf '%s' "${out%,}"
}

record_is_valid() {
  if [[ "${C_SHA[$1]:-}" != "$2" ]]; then return 1; fi
  if [[ "${C_SIG[$1]:-}" != "$(flags_signature)" ]]; then return 1; fi
  if [[ "${C_DEPS[$1]:-}" != "$3" ]]; then return 1; fi
  if [[ "${C_DEPH[$1]:-}" != "$4" ]]; then return 1; fi
  return 0
}

store_record() {
  C_SHA["$1"]="$2"
  C_SIG["$1"]="$(flags_signature)"
  C_DEPS["$1"]="$3"
  C_DEPH["$1"]="$4"
}

write_cache_index() {
  mkdir -p "$CACHE_META"
  local tmp="$CACHE_INDEX.tmp"
  local f
  printf '# mqvhdl cache index v1 — do not edit\n' > "$tmp"
  while IFS= read -r f; do
    if [[ -z "$f" ]]; then continue; fi
    printf '%s|%s|%s|%s|%s\n' "$f" "${C_SHA[$f]:-}" "${C_SIG[$f]:-}" "${C_DEPS[$f]:-}" "${C_DEPH[$f]:-}" >> "$tmp"
  done < <(printf '%s\n' "${!C_SHA[@]}" | LC_ALL=C sort)
  mv "$tmp" "$CACHE_INDEX"
}

closure_fingerprint() {
  local f
  {
    while IFS= read -r f; do
      if [[ -z "$f" ]]; then continue; fi
      printf '%s:%s\n' "$f" "${SHA_NOW[$f]:-missing}"
    done < <(printf '%s\n' "${POST_ORDER[@]}" | LC_ALL=C sort)
  } | hash_stdin
}

# ─────────────────────────────────────────────
# Build engine
# ─────────────────────────────────────────────

ANALYZED_COUNT=0
CACHED_COUNT=0

analyze_closure() {
  local total=${#POST_ORDER[@]}
  if (( total == 0 )); then
    warn "Nothing to analyze."
    write_cache_index
    return 0
  fi
  ANALYZED_COUNT=0
  CACHED_COUNT=0
  local i=0 file sha deps deph
  for file in "${POST_ORDER[@]}"; do
    i=$((i + 1))
    sha="$(hash_file "$file")"
    SHA_NOW["$file"]="$sha"
    deps="${CLOSURE_DEPS[$file]:-}"
    deph="$(dep_hashes_string "$deps")"
    if record_is_valid "$file" "$sha" "$(deps_to_index "$deps")" "$deph"; then
      CACHED_COUNT=$((CACHED_COUNT + 1))
      printf '%s  [%d/%d] %-10s %s%s\n' "$DIM" "$i" "$total" "cached" "$file" "$RESET"
    else
      printf '%s  [%d/%d] %-10s %s%s%s\n' "$BLUE" "$i" "$total" "analyze" "$BOLD" "$file" "$RESET"
      if ! ghdl -a "${GHDL_FLAGS[@]}" "$file"; then
        error "Analysis failed: $file"
        return 1
      fi
      ANALYZED_COUNT=$((ANALYZED_COUNT + 1))
      store_record "$file" "$sha" "$(deps_to_index "$deps")" "$deph"
    fi
  done
  echo
  if (( ANALYZED_COUNT == 0 )); then
    success "All ${total} file(s) up to date (cache hit)."
  else
    success "Analyzed ${ANALYZED_COUNT}, reused ${CACHED_COUNT} (${total} files)."
  fi
  write_cache_index
}

elaborate_testbench() {
  local tb="$1"
  local sig
  sig="$(closure_fingerprint)|$(flags_signature)"
  local rec="$CACHE_META/elab_${tb}.rec"
  local prev_sig="" prev_bin=""
  if [[ -f "$rec" ]]; then
    prev_sig="$(sed -n 's/^sig=//p' "$rec" | head -n 1)"
    prev_bin="$(sed -n 's/^bin=//p' "$rec" | head -n 1)"
  fi
  if [[ "$prev_sig" == "$sig" ]]; then
    if [[ -z "$prev_bin" || -x "$prev_bin" ]]; then
      ELAB_BIN="$prev_bin"
      dim "elaboration cached for $tb"
      return 0
    fi
  fi

  info "Elaborating ${BOLD}$tb${RESET}"
  if ! ghdl -e "${GHDL_FLAGS[@]}" "$tb"; then
    error "Elaboration failed: $tb"
    return 1
  fi

  # Compiled backends (gcc/llvm) produce a binary; mcode does not.
  local bin=""
  if [[ -x "$CACHE_GHDL/$tb" ]]; then
    bin="$CACHE_GHDL/$tb"
  elif [[ -x "$tb" ]]; then
    bin="$PWD/$tb"
  fi
  if [[ -n "$bin" ]]; then
    mkdir -p "$BUILD_BIN"
    if cp -f "$bin" "$BUILD_BIN/$tb" 2>/dev/null; then
      ELAB_BIN="$BUILD_BIN/$tb"
    else
      ELAB_BIN="$bin"
    fi
  else
    ELAB_BIN=""
  fi

  {
    printf 'sig=%s\n' "$sig"
    printf 'bin=%s\n' "$ELAB_BIN"
  } > "$rec"
  success "Elaborated $tb"
}

write_lock_file() {
  local tmp="$LOCK_FILE.tmp"
  local f deps_idx
  {
    printf '# mqvhdl lock file — generated by mqvhdl %s — do not edit\n' "$VERSION"
    printf 'lock_format=1\n'
    printf 'tool_version=%s\n' "$VERSION"
    printf 'ghdl_version=%s\n' "$GHDL_VERSION"
    printf 'std=%s\n' "$STD"
    printf 'ieee=%s\n' "$IEEE"
    printf 'relaxed=%s\n' "$RELAXED"
    printf 'fexplicit=%s\n' "$FEXPLICIT"
    printf 'wave_format=%s\n' "$WAVE_FORMAT"
    printf 'wave_open=%s\n' "$WAVE_OPEN"
    printf 'wave_keep=%s\n' "$WAVE_KEEP"
    printf 'source_dir=%s\n' "$SOURCE_DIR"
    printf 'testbench_dir=%s\n' "$TESTBENCH_DIR"
    printf 'updated=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    printf '\n[files]\n'
    while IFS= read -r f; do
      if [[ -z "$f" ]]; then continue; fi
      deps_idx="$(printf '%s' "${CLOSURE_DEPS[$f]:-}" | paste -sd, -)"
      printf '%s|%s|%s|%s\n' "$f" "${SHA_NOW[$f]:-${C_SHA[$f]:-}}" "${FILE_DEFS[$f]:-}" "$deps_idx"
    done < <(printf '%s\n' "${!FILE_DEFS[@]}" | LC_ALL=C sort)
  } > "$tmp"
  mv "$tmp" "$LOCK_FILE"
  dim "lock file updated: $LOCK_FILE"
}
