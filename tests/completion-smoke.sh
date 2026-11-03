#!/usr/bin/env bash
# Tests the mqvhdl Bash completion script without requiring GHDL or GTKWave.
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
COMPLETION_FILE="$REPO_ROOT/completions/mqvhdl.bash"
[[ -s "$COMPLETION_FILE" ]] || { echo "Missing completion file: $COMPLETION_FILE" >&2; exit 1; }

WORK_DIR="$(mktemp -d)"
trap 'rm -rf -- "$WORK_DIR"' EXIT
cd "$WORK_DIR"

mkdir -p rtl verification build/wave/sessions
cat > .mqvhdl <<'CONFIG'
source_dir=rtl
testbench_dir=verification
CONFIG

cat > rtl/and_gate.vhd <<'VHDL'
entity and_gate is
end entity and_gate;
VHDL

cat > verification/and_gate_tb.vhd <<'VHDL'
entity and_gate_tb is
end entity and_gate_tb;
VHDL

: > build/wave/and_gate_run.ghw
: > build/wave/reference.vcd
: > build/wave/sessions/debug.gtkw

# shellcheck source=../completions/mqvhdl.bash
source "$COMPLETION_FILE"

complete_as() {
  COMP_WORDS=("$@")
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  _mqvhdl
}

contains() {
  local needle="$1" item
  shift
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

complete_as mqvhdl ''
contains generate "${COMPREPLY[@]}" || { echo 'Root command completion failed.' >&2; exit 1; }

complete_as mqvhdl run --tb ''
contains and_gate_tb "${COMPREPLY[@]}" || { echo 'Testbench entity completion failed.' >&2; exit 1; }

complete_as mqvhdl generate architecture ''
contains and_gate "${COMPREPLY[@]}" || { echo 'Source entity completion failed.' >&2; exit 1; }

complete_as mqvhdl init -t ''
contains verification "${COMPREPLY[@]}" || { echo 'Init testbench-directory completion failed.' >&2; exit 1; }

complete_as mqvhdl run --format ''
contains ghw "${COMPREPLY[@]}" || { echo 'Waveform format completion failed.' >&2; exit 1; }

complete_as mqvhdl wave open ''
contains latest "${COMPREPLY[@]}" || { echo 'Latest waveform completion failed.' >&2; exit 1; }
contains and_gate_run "${COMPREPLY[@]}" || { echo 'Waveform name completion failed.' >&2; exit 1; }

complete_as mqvhdl wave session remove ''
contains debug "${COMPREPLY[@]}" || { echo 'GTKWave session completion failed.' >&2; exit 1; }

complete_as mqvhdl wave open latest --session ''
contains debug "${COMPREPLY[@]}" || { echo 'Waveform session option completion failed.' >&2; exit 1; }

complete_as mqvhdl wave compare baseline final ''
contains --separate "${COMPREPLY[@]}" || { echo 'Waveform compare option completion failed.' >&2; exit 1; }

complete_as mqvhdl add process rtl/and_gate.vhd ''
contains --sensitivity "${COMPREPLY[@]}" || { echo 'Process helper option completion failed.' >&2; exit 1; }

echo '✓ mqvhdl Bash completion tests passed.'
