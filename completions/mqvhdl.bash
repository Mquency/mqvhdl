# Bash completion for mqvhdl.
#
# Install in one of these locations:
#   ~/.local/share/bash-completion/completions/mqvhdl
#   /usr/share/bash-completion/completions/mqvhdl
#
# The completion intentionally uses only Bash builtins and common POSIX tools.

_mqvhdl_project_root() {
  local dir="$PWD"
  while [[ "$dir" != / ]]; do
    if [[ -f "$dir/.mqvhdl" ]]; then
      printf '%s\n' "$dir"
      return 0
    fi
    dir="${dir%/*}"
    [[ -n "$dir" ]] || dir="/"
  done
  [[ -f /.mqvhdl ]] && { printf '/\n'; return 0; }
  return 1
}

_mqvhdl_config_value() {
  local config="$1" key="$2"
  awk -F= -v wanted="$key" '
    {
      line=$0
      sub(/^[[:space:]]*/, "", line)
      if (line ~ /^#/ || index(line, "=") == 0) next
      name=line
      sub(/=.*/, "", name)
      gsub(/[[:space:]]/, "", name)
      if (name != wanted) next
      value=line
      sub(/^[^=]*=/, "", value)
      sub(/[[:space:]]*#.*/, "", value)
      sub(/^[[:space:]]*/, "", value)
      sub(/[[:space:]]*$/, "", value)
    }
    END { if (value != "") print value }
  ' "$config" 2>/dev/null
}

_mqvhdl_project_dir() {
  local key="$1" root value
  root="$(_mqvhdl_project_root)" || return 1
  value="$(_mqvhdl_config_value "$root/.mqvhdl" "$key")"
  case "$key" in
    source_dir) value="${value:-src}" ;;
    testbench_dir) value="${value:-tb}" ;;
  esac
  if [[ "$value" == /* ]]; then
    printf '%s\n' "$value"
  else
    printf '%s/%s\n' "$root" "$value"
  fi
}

_mqvhdl_entities() {
  local kind="${1:-tb}" dir file
  case "$kind" in
    tb) dir="$(_mqvhdl_project_dir testbench_dir)" || return 0 ;;
    source) dir="$(_mqvhdl_project_dir source_dir)" || return 0 ;;
    *) return 0 ;;
  esac
  [[ -d "$dir" ]] || return 0

  while IFS= read -r -d '' file; do
    # Strip VHDL line comments before looking for entity declarations.
    sed -E 's/--.*$//' "$file" 2>/dev/null \
      | grep -Eio 'entity[[:space:]]+[a-z][a-z0-9_]*[[:space:]]+is' \
      | awk '{ print $2 }'
  done < <(find "$dir" -type f \( -iname '*.vhd' -o -iname '*.vhdl' \) -print0 2>/dev/null) \
    | LC_ALL=C sort -fu
}

_mqvhdl_wave_names() {
  local root file name
  root="$(_mqvhdl_project_root)" || return 0
  [[ -d "$root/build/wave" ]] || return 0
  printf '%s\n' latest
  while IFS= read -r -d '' file; do
    name="${file##*/}"
    name="${name%.*}"
    printf '%s\n' "$name"
  done < <(find "$root/build/wave" -maxdepth 1 -type f \
    \( -name '*.ghw' -o -name '*.vcd' -o -name '*.fst' \) -print0 2>/dev/null)
}

_mqvhdl_session_names() {
  local root file name
  root="$(_mqvhdl_project_root)" || return 0
  [[ -d "$root/build/wave/sessions" ]] || return 0
  while IFS= read -r -d '' file; do
    name="${file##*/}"
    printf '%s\n' "${name%.gtkw}"
  done < <(find "$root/build/wave/sessions" -type f -name '*.gtkw' -print0 2>/dev/null)
}

_mqvhdl_complete_words() {
  local words="$1" cur="$2"
  mapfile -t COMPREPLY < <(compgen -W "$words" -- "$cur")
}

_mqvhdl_complete_files() {
  local cur="$1"
  mapfile -t COMPREPLY < <(compgen -f -- "$cur")
}

_mqvhdl_complete_dirs() {
  local cur="$1"
  mapfile -t COMPREPLY < <(compgen -d -- "$cur")
}

_mqvhdl() {
  local cur prev command sub sub2
  COMPREPLY=()
  cur="${COMP_WORDS[COMP_CWORD]}"
  prev="${COMP_WORDS[COMP_CWORD-1]:-}"
  command="${COMP_WORDS[1]:-}"
  sub="${COMP_WORDS[2]:-}"
  sub2="${COMP_WORDS[3]:-}"

  # Complete values for options regardless of their position.
  case "$prev" in
    --tb)
      _mqvhdl_complete_words "$(_mqvhdl_entities tb)" "$cur"
      return 0
      ;;
    -t)
      if [[ "$command" == init ]]; then
        _mqvhdl_complete_dirs "$cur"
      else
        _mqvhdl_complete_words "$(_mqvhdl_entities tb)" "$cur"
      fi
      return 0
      ;;
    --format)
      _mqvhdl_complete_words 'ghw vcd fst' "$cur"
      return 0
      ;;
    --assert-level)
      _mqvhdl_complete_words 'note warning error failure none' "$cur"
      return 0
      ;;
    --std)
      _mqvhdl_complete_words '87 93 00 02 08 19' "$cur"
      return 0
      ;;
    --source-dir|--testbench-dir|--dir)
      _mqvhdl_complete_dirs "$cur"
      return 0
      ;;
    --file)
      _mqvhdl_complete_files "$cur"
      return 0
      ;;
    --keep)
      _mqvhdl_complete_words '0 5 10 20 50 100' "$cur"
      return 0
      ;;
    --session)
      _mqvhdl_complete_words "$(_mqvhdl_session_names)" "$cur"
      return 0
      ;;
    --name)
      return 0
      ;;
  esac

  if (( COMP_CWORD == 1 )); then
    _mqvhdl_complete_words \
      'init list build run test regress generate gen add wave clean help --help --version -v' \
      "$cur"
    return 0
  fi

  case "$command" in
    init)
      _mqvhdl_complete_words '-s --source-dir -t --testbench-dir --std -h --help' "$cur"
      ;;

    list|clean|help)
      _mqvhdl_complete_words '-h --help' "$cur"
      ;;

    build)
      _mqvhdl_complete_words '-t --tb -e --elaborate -a --analyze --all -h --help' "$cur"
      ;;

    run)
      _mqvhdl_complete_words \
        '-t --tb -o --output --format --stop-time --assert-level --generic --no-wave --no-open --open --no-wave-opt -g --ghw -h --help' \
        "$cur"
      ;;

    test|regress)
      _mqvhdl_complete_words \
        '-t --tb --format --stop-time --assert-level --no-wave --fail-fast -h --help' \
        "$cur"
      ;;

    generate|gen)
      if (( COMP_CWORD == 2 )); then
        _mqvhdl_complete_words 'entity architecture tb testbench package -h --help' "$cur"
      elif (( COMP_CWORD == 3 )) && [[ "$sub" == architecture || "$sub" == tb || "$sub" == testbench ]]; then
        _mqvhdl_complete_words "$(_mqvhdl_entities source)" "$cur"
      else
        _mqvhdl_complete_words \
          '--port --ports --generic --use --name --dir --file --append --duration --clock-period --no-clock --force -h --help' \
          "$cur"
      fi
      ;;

    add)
      if (( COMP_CWORD == 2 )); then
        _mqvhdl_complete_words 'signal process -h --help' "$cur"
      elif (( COMP_CWORD == 3 )); then
        _mqvhdl_complete_files "$cur"
      elif [[ "$sub" == process ]]; then
        _mqvhdl_complete_words '--name --sensitivity' "$cur"
      fi
      ;;

    wave)
      case "$sub" in
        session|sessions)
          if (( COMP_CWORD == 3 )); then
            _mqvhdl_complete_words 'list create new remove rm -h --help' "$cur"
          elif [[ "$sub2" == remove || "$sub2" == rm ]]; then
            _mqvhdl_complete_words "$(_mqvhdl_session_names)" "$cur"
          elif [[ "$sub2" == create || "$sub2" == new ]]; then
            if (( COMP_CWORD == 4 )); then
              _mqvhdl_complete_words "$(_mqvhdl_wave_names) --name --signal --force --help" "$cur"
            else
              _mqvhdl_complete_words '--name --signal --force --help' "$cur"
            fi
          elif [[ "$sub2" == list || "$sub2" == ls ]]; then
            _mqvhdl_complete_words '--help' "$cur"
          fi
          ;;
        options|signals)
          if (( COMP_CWORD == 3 )); then
            _mqvhdl_complete_words "$(_mqvhdl_entities tb) --help" "$cur"
          else
            _mqvhdl_complete_words '--edit --reset --help' "$cur"
          fi
          ;;
        open|view)
          if (( COMP_CWORD == 3 )); then
            _mqvhdl_complete_words "$(_mqvhdl_wave_names) --help" "$cur"
          else
            _mqvhdl_complete_words '--session --help' "$cur"
          fi
          ;;
        info)
          if (( COMP_CWORD == 3 )); then
            _mqvhdl_complete_words "$(_mqvhdl_wave_names) --help" "$cur"
          fi
          ;;
        compare|diff)
          if (( COMP_CWORD <= 4 )); then
            _mqvhdl_complete_words "$(_mqvhdl_wave_names)" "$cur"
          else
            _mqvhdl_complete_words '--separate --help' "$cur"
          fi
          ;;
        prune|clean)
          _mqvhdl_complete_words '--keep --yes -y -h --help' "$cur"
          ;;
        list|ls)
          _mqvhdl_complete_words '--help' "$cur"
          ;;
        help|-h|--help|'')
          _mqvhdl_complete_words 'list ls open view info compare diff session sessions options signals prune clean help -h --help' "$cur"
          ;;
        *)
          _mqvhdl_complete_words 'list open info compare session options prune help' "$cur"
          ;;
      esac
      ;;

    *)
      ;;
  esac

  return 0
}

complete -o bashdefault -o default -F _mqvhdl mqvhdl
