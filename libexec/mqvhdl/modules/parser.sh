# shellcheck shell=bash
# ─────────────────────────────────────────────
# VHDL parsing (regex-based, comments stripped,
# names normalized to lowercase — VHDL is
# case-insensitive)
# ─────────────────────────────────────────────

# Reserved words that must never be treated as an instantiated unit
KW_BLACKLIST="process block assert generate postponed case if for while default
others when entity component configuration attribute file disconnect use library
context begin end then loop wait report next exit null return"
KW_NAME_EXTRA="in out inout buffer linkage open is"

read_stripped() {
  sed -E 's/--.*$//' "$1" | tr '[:upper:]' '[:lower:]'
}

# Echoes declaration tokens: "kind:name" separated by spaces.
# kinds: entity, package, pkgbody, config, context, arch (arch:<entity>)
get_defs() {
  awk '
    {
      line=tolower($0); sub(/--.*/, "", line)
      sub(/^[[:space:]]+/, "", line)
      if (match(line, /^[[:space:]]*entity[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is([[:space:]].*)?$/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "entity:" a[2]
      } else if (match(line, /^[[:space:]]*package[[:space:]]+body[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is([[:space:]].*)?$/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "pkgbody:" a[3]
      } else if (match(line, /^[[:space:]]*package[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is([[:space:]].*)?$/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "package:" a[2]
      } else if (match(line, /^[[:space:]]*configuration[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+of[[:space:]]+[a-z][a-z0-9_]*/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "config:" a[2]
      } else if (match(line, /^[[:space:]]*context[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is([[:space:]].*)?$/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "context:" a[2]
      } else if (match(line, /^[[:space:]]*architecture[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+of[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is([[:space:]].*)?$/)) {
        split(substr(line, RSTART, RLENGTH), a, /[[:space:]]+/); print "arch:" a[4]
      }
    }
  ' "$1" | paste -sd' ' -
}

declare -A ENT_FILE PKG_FILE PKGBODY_FILE CFG_FILE CTX_FILE FILE_DEFS ARCH_MAP UNRES_WARNED

register_defs() {
  local file="$1" tokens="$2"
  FILE_DEFS["$file"]="$tokens"
  local token kind name existing
  for token in $tokens; do
    kind="${token%%:*}"
    name="${token#*:}"
    case "$kind" in
      entity)
        existing="${ENT_FILE[$name]:-}"
        if [[ -z "$existing" ]]; then ENT_FILE["$name"]="$file"
        elif [[ "$existing" != "$file" ]]; then warn "entity '$name' redefined in $file (first seen: $existing)"; fi
        ;;
      package)
        existing="${PKG_FILE[$name]:-}"
        if [[ -z "$existing" ]]; then PKG_FILE["$name"]="$file"
        elif [[ "$existing" != "$file" ]]; then warn "package '$name' redefined in $file (first seen: $existing)"; fi
        ;;
      pkgbody)
        existing="${PKGBODY_FILE[$name]:-}"
        if [[ -z "$existing" ]]; then PKGBODY_FILE["$name"]="$file"
        elif [[ "$existing" != "$file" ]]; then warn "package body '$name' redefined in $file (first seen: $existing)"; fi
        ;;
      config)
        existing="${CFG_FILE[$name]:-}"
        if [[ -z "$existing" ]]; then CFG_FILE["$name"]="$file"
        elif [[ "$existing" != "$file" ]]; then warn "configuration '$name' redefined in $file (first seen: $existing)"; fi
        ;;
      context)
        existing="${CTX_FILE[$name]:-}"
        if [[ -z "$existing" ]]; then CTX_FILE["$name"]="$file"
        elif [[ "$existing" != "$file" ]]; then warn "context '$name' redefined in $file (first seen: $existing)"; fi
        ;;
      arch)
        ARCH_MAP["$name"]+="$file"$'\n'
        ;;
    esac
  done
}

warn_unresolved() {
  local key="$1|$2"
  if [[ -z "${UNRES_WARNED[$key]:-}" ]]; then
    UNRES_WARNED["$key"]=1
    warn "unresolved reference to $2 in $1 — skipping"
  fi
}

# Echoes the resolved dependency files of $1 (newline separated, sorted, unique).
get_refs() {
  local file="$1"
  local stripped
  stripped="$(read_stripped "$file")"
  local -A seen=()
  local -a deps=()
  local n f f2 t kind name label changed

  add_resolved() {
    if [[ -n "$1" && "$1" != "$file" && -z "${seen[$1]:-}" ]]; then
      seen["$1"]=1
      deps+=("$1")
    fi
  }

  # use work.<pkg>[.all]
  while IFS= read -r n; do
    if [[ -z "$n" || "$n" == "all" ]]; then continue; fi
    add_resolved "${PKG_FILE[$n]:-}"
    if [[ -z "${PKG_FILE[$n]:-}" ]]; then warn_unresolved "$file" "package 'work.$n'"; fi
  done < <(grep -oE 'use[[:space:]]+work\.[a-z][a-z0-9_]*' <<<"$stripped" | sed -E 's/^use[[:space:]]+work\.//')

  # context work.<ctx>
  while IFS= read -r n; do
    if [[ -z "$n" ]]; then continue; fi
    add_resolved "${CTX_FILE[$n]:-}"
    if [[ -z "${CTX_FILE[$n]:-}" ]]; then warn_unresolved "$file" "context 'work.$n'"; fi
  done < <(grep -oE 'context[[:space:]]+work\.[a-z][a-z0-9_]*' <<<"$stripped" | sed -E 's/^context[[:space:]]+work\.//')

  # direct entity instantiation / configuration binding: entity work.<ent>
  while IFS= read -r n; do
    if [[ -z "$n" ]]; then continue; fi
    add_resolved "${ENT_FILE[$n]:-}"
    if [[ -z "${ENT_FILE[$n]:-}" ]]; then warn_unresolved "$file" "entity 'work.$n'"; fi
  done < <(grep -oE 'entity[[:space:]]+work\.[a-z][a-z0-9_]*' <<<"$stripped" | sed -E 's/^entity[[:space:]]+work\.//')

  # package instantiation: ... new work.<pkg>
  while IFS= read -r n; do
    if [[ -z "$n" ]]; then continue; fi
    add_resolved "${PKG_FILE[$n]:-}"
    if [[ -z "${PKG_FILE[$n]:-}" ]]; then warn_unresolved "$file" "package 'work.$n' (package instantiation)"; fi
  done < <(grep -oE 'new[[:space:]]+work\.[a-z][a-z0-9_]*' <<<"$stripped" | sed -E 's/^new[[:space:]]+work\.//')

  # configuration <c> of <entity>
  while IFS= read -r n; do
    if [[ -z "$n" ]]; then continue; fi
    add_resolved "${ENT_FILE[$n]:-}"
    if [[ -z "${ENT_FILE[$n]:-}" ]]; then warn_unresolved "$file" "entity 'work.$n' (bound by configuration)"; fi
  done < <(sed -nE 's/^[[:space:]]*configuration[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+of[[:space:]]+([a-z][a-z0-9_]*).*/\1/p' <<<"$stripped")

  # declarations in this file that require other files to be analyzed first
  for t in ${FILE_DEFS[$file]}; do
    kind="${t%%:*}"; name="${t#*:}"
    case "$kind" in
      pkgbody)
        add_resolved "${PKG_FILE[$name]:-}"
        if [[ -z "${PKG_FILE[$name]:-}" ]]; then warn_unresolved "$file" "package '$name' (body without declaration in project)"; fi
        ;;
      arch)
        add_resolved "${ENT_FILE[$name]:-}"
        if [[ -z "${ENT_FILE[$name]:-}" ]]; then warn_unresolved "$file" "entity '$name' (architecture without entity in project)"; fi
        ;;
    esac
  done

  # label : name  →  component/entity/configuration instantiation
  # (default binding: component <name> binds to entity work.<name>)
  while IFS='|' read -r label name; do
    if [[ -z "$name" ]]; then continue; fi
    if [[ " $KW_BLACKLIST $KW_NAME_EXTRA " == *" $name "* ]]; then continue; fi
    if [[ " $KW_BLACKLIST " == *" $label "* ]]; then continue; fi
    f="${ENT_FILE[$name]:-}"
    if [[ -z "$f" ]]; then f="${CFG_FILE[$name]:-}"; fi
    add_resolved "$f"    # unresolved names are silently ignored here
  done < <(grep -E '^[[:space:]]*[a-z][a-z0-9_]*[[:space:]]*:[[:space:]]*[a-z][a-z0-9_]*' <<<"$stripped" \
           | sed -nE 's/^[[:space:]]*([a-z][a-z0-9_]*)[[:space:]]*:[[:space:]]*([a-z][a-z0-9_]*).*/\1|\2/p')

  if (( ${#deps[@]} > 0 )); then
    printf '%s\n' "${deps[@]}" | LC_ALL=C sort -u
  fi
}

# ─────────────────────────────────────────────
# Dependency graph (DFS, cycle detection)
# ─────────────────────────────────────────────

declare -A NODE_STATE CLOSURE_DEPS
declare -a DFS_STACK=() POST_ORDER=()

reset_graph() {
  unset NODE_STATE CLOSURE_DEPS
  declare -gA NODE_STATE CLOSURE_DEPS
  DFS_STACK=()
  POST_ORDER=()
}

visit_file() {
  local file="$1"
  local st="${NODE_STATE[$file]:-0}"
  if (( st == 2 )); then return 0; fi
  if (( st == 1 )); then
    error "Circular dependency detected:"
    local f started=0
    for f in "${DFS_STACK[@]}"; do
      if [[ "$f" == "$file" ]]; then started=1; fi
      if (( started )); then hint "→ $f"; fi
    done
    hint "→ $file"
    exit 1
  fi

  # If a companion unit is requested directly (e.g. --all sorts its file
  # before the entity/specification), visit its owner first. The owner then
  # expands its companions in the required analysis order.
  local owner_token owner_kind owner_name owner_file
  for owner_token in ${FILE_DEFS[$file]:-}; do
    owner_kind="${owner_token%%:*}"
    owner_name="${owner_token#*:}"
    owner_file=""
    case "$owner_kind" in
      arch)    owner_file="${ENT_FILE[$owner_name]:-}" ;;
      pkgbody) owner_file="${PKG_FILE[$owner_name]:-}" ;;
    esac
    if [[ -n "$owner_file" && "$owner_file" != "$file" && "${NODE_STATE[$owner_file]:-0}" == 0 ]]; then
      visit_file "$owner_file"
    fi
  done
  if [[ "${NODE_STATE[$file]:-0}" == 2 ]]; then return 0; fi

  NODE_STATE["$file"]=1
  DFS_STACK+=("$file")
  local deps
  deps="$(get_refs "$file")"
  CLOSURE_DEPS["$file"]="$deps"
  local dep
  while IFS= read -r dep; do
    if [[ -z "$dep" ]]; then continue; fi
    visit_file "$dep"
  done <<<"$deps"
  local last=$(( ${#DFS_STACK[@]} - 1 ))
  unset "DFS_STACK[$last]"
  NODE_STATE["$file"]=2
  POST_ORDER+=("$file")     # direct dependencies first

  # A design unit's companion units must follow it in analysis order:
  # entity -> architectures, package declaration -> package body. Expanding
  # after the owner is marked complete avoids artificial dependency cycles.
  local token kind name companion
  for token in ${FILE_DEFS[$file]:-}; do
    kind="${token%%:*}"
    name="${token#*:}"
    case "$kind" in
      entity)
        while IFS= read -r companion; do
          [[ -z "$companion" || "$companion" == "$file" ]] && continue
          visit_file "$companion"
        done <<<"${ARCH_MAP[$name]:-}"
        ;;
      package)
        companion="${PKGBODY_FILE[$name]:-}"
        if [[ -n "$companion" && "$companion" != "$file" ]]; then
          visit_file "$companion"
        fi
        ;;
    esac
  done
}

declare -a SOURCE_FILES=() TB_FILES=() FILES_COLLECTED=()
TB_ENTITIES=()

collect_vhdl_files() {
  FILES_COLLECTED=()
  if [[ ! -d "$1" ]]; then return 0; fi
  local f
  while IFS= read -r -d '' f; do
    FILES_COLLECTED+=("$f")
  done < <(find "$1" -type f \( -iname '*.vhd' -o -iname '*.vhdl' \) -print0 | LC_ALL=C sort -z)
}

scan_project() {
  collect_vhdl_files "$SOURCE_DIR"
  SOURCE_FILES=("${FILES_COLLECTED[@]}")
  collect_vhdl_files "$TESTBENCH_DIR"
  TB_FILES=("${FILES_COLLECTED[@]}")
  local f
  for f in "${SOURCE_FILES[@]}"; do
    register_defs "$f" "$(get_defs "$f")"
  done
  for f in "${TB_FILES[@]}"; do
    register_defs "$f" "$(get_defs "$f")"
  done
}

collect_tb_entities() {
  TB_ENTITIES=()
  local f t
  for f in "${TB_FILES[@]}"; do
    for t in ${FILE_DEFS[$f]:-}; do
      case "$t" in
        entity:*) TB_ENTITIES+=("${t#entity:}") ;;
      esac
    done
  done
  if (( ${#TB_ENTITIES[@]} > 0 )); then
    mapfile -t TB_ENTITIES < <(printf '%s\n' "${TB_ENTITIES[@]}" | LC_ALL=C sort -u)
  fi
}

# ─────────────────────────────────────────────
# Testbench selection (flag / auto / menu)
# ─────────────────────────────────────────────

SELECTED_TB=""

select_testbench() {
  local requested="${1:-}"
  SELECTED_TB=""

  if [[ -n "$requested" ]]; then
    local want
    want="$(printf '%s' "$requested" | tr '[:upper:]' '[:lower:]')"
    local tb
    for tb in "${TB_ENTITIES[@]}"; do
      if [[ "$tb" == "$want" ]]; then SELECTED_TB="$tb"; break; fi
    done
    if [[ -z "$SELECTED_TB" ]]; then
      error "Testbench not found: $requested"
      if (( ${#TB_ENTITIES[@]} > 0 )); then
        hint "Available testbenches:"
        for tb in "${TB_ENTITIES[@]}"; do hint "• $tb"; done
      else
        hint "No testbench entities found in $TESTBENCH_DIR/."
      fi
      exit 1
    fi
    return 0
  fi

  if (( ${#TB_ENTITIES[@]} == 0 )); then
    error "No testbench entities found in $TESTBENCH_DIR/."
    exit 1
  fi

  if (( ${#TB_ENTITIES[@]} == 1 )); then
    SELECTED_TB="${TB_ENTITIES[0]}"
    info "Single testbench found, using: ${BOLD}$SELECTED_TB${RESET}"
    return 0
  fi

  if [[ ! -t 0 ]]; then
    error "Multiple testbenches found — specify one with --tb."
    local tb
    for tb in "${TB_ENTITIES[@]}"; do hint "• $tb"; done
    exit 1
  fi

  echo
  warn "Multiple testbenches found — pick one:"
  echo
  local i=1 tb
  for tb in "${TB_ENTITIES[@]}"; do
    printf '   %s%2d)%s  %s%s%s  %s(%s)%s\n' \
      "$BOLD" "$i" "$RESET" "$CYAN" "$tb" "$RESET" "$DIM" "${ENT_FILE[$tb]:-}" "$RESET"
    i=$((i + 1))
  done
  echo
  info "Tip: 'mqvhdl run --tb <entity>' (or 'build --tb') skips this menu."
  echo
  local choice
  if ! read -r -p "Select testbench [1-${#TB_ENTITIES[@]}]: " choice; then
    echo
    error "No selection made."
    exit 1
  fi
  if [[ ! "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 )) || (( choice > ${#TB_ENTITIES[@]} )); then
    error "Invalid selection: $choice"
    exit 1
  fi
  SELECTED_TB="${TB_ENTITIES[$((choice - 1))]}"
  info "Selected: ${BOLD}$SELECTED_TB${RESET}"
}
