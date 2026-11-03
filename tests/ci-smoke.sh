#!/usr/bin/env bash
# Headless integration smoke tests for mqvhdl.
# Requires: Bash >= 4.2, GHDL, Python 3, and sha256sum or shasum.

set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
MQVHDL="$REPO_ROOT/mqvhdl"

fail() {
  printf '✗ %s\n' "$*" >&2
  exit 1
}

for command_name in bash ghdl python3; do
  command -v "$command_name" >/dev/null 2>&1 || fail "Required command not found: $command_name"
done

if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
  fail 'mqvhdl requires sha256sum or shasum for its build cache.'
fi

[[ -x "$MQVHDL" ]] || fail "mqvhdl is missing or not executable: $MQVHDL"

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf -- "$WORK_DIR"
}
trap cleanup EXIT

cp -- "$MQVHDL" "$WORK_DIR/mqvhdl"
chmod 0755 "$WORK_DIR/mqvhdl"
cd -- "$WORK_DIR"

printf '\n== Check non-destructive help paths ==\n'
./mqvhdl list --help >/dev/null
./mqvhdl clean --help >/dev/null

printf '\n== Initialize isolated project ==\n'
./mqvhdl init --std 93

cat > src/and_gate.vhd <<'VHDL'
library ieee;
use ieee.std_logic_1164.all;

entity and_gate is
  port (
    a : in  std_logic;
    b : in  std_logic;
    y : out std_logic
  );
end entity and_gate;

architecture rtl of and_gate is
begin
  y <= a and b;
end architecture rtl;
VHDL

printf '\n== Exercise design-unit and testbench generators ==\n'
./mqvhdl generate entity counter \
  --generic WIDTH:positive:8 \
  --port clk:in:std_logic \
  --port 'q:out:std_logic_vector(WIDTH-1 downto 0)'
./mqvhdl generate architecture counter --name rtl
./mqvhdl add signal src/counter_rtl.vhd "count : unsigned(7 downto 0) := (others => '0')"
./mqvhdl add process src/counter_rtl.vhd --name idle
./mqvhdl generate package common_types
./mqvhdl generate tb and_gate --duration 50ns

grep -Fq 'dut_i : entity work.and_gate' tb/and_gate_tb.vhd || fail 'Generated testbench is missing its DUT instance.'
grep -Fq 'a => s_a' tb/and_gate_tb.vhd || fail 'Generated testbench is missing its port mapping.'

printf '\n== Analyze generated VHDL units ==\n'
./mqvhdl build --all

printf '\n== Compile and run the generated testbench scaffold ==\n'
./mqvhdl build --tb and_gate_tb
./mqvhdl run --tb and_gate_tb --no-wave

printf '\n== Replace starter stimulus with self-checking vectors ==\n'
cat > tb/and_gate_tb.vhd <<'VHDL'
-- mqvhdl:stop-time=50ns
library ieee;
use ieee.std_logic_1164.all;

entity and_gate_tb is
end entity and_gate_tb;

architecture sim of and_gate_tb is
  signal a : std_logic := '0';
  signal b : std_logic := '0';
  signal y : std_logic;
begin
  dut_i : entity work.and_gate
    port map (
      a => a,
      b => b,
      y => y
    );

  stimulus : process
  begin
    a <= '0'; b <= '0';
    wait for 10 ns;
    assert y = '0' report "AND(0,0) should be 0" severity failure;

    a <= '0'; b <= '1';
    wait for 10 ns;
    assert y = '0' report "AND(0,1) should be 0" severity failure;

    a <= '1'; b <= '0';
    wait for 10 ns;
    assert y = '0' report "AND(1,0) should be 0" severity failure;

    a <= '1'; b <= '1';
    wait for 10 ns;
    assert y = '1' report "AND(1,1) should be 1" severity failure;

    report "and_gate self-checking test passed" severity note;
    wait;
  end process;
end architecture sim;
VHDL

printf '\n== Exercise simulation and waveform library ==\n'
./mqvhdl run --tb and_gate_tb --no-open --format ghw
test -s build/wave/and_gate_tb.ghw || fail 'Expected GHW waveform was not created.'
./mqvhdl wave list
./mqvhdl wave info latest
./mqvhdl wave session create latest --name ci-smoke --signal and_gate_tb.a
test -s build/wave/sessions/ci-smoke.gtkw || fail 'Expected GTKWave session was not created.'

printf '\n== Exercise batch regression ==\n'
./mqvhdl test --no-wave --fail-fast
test -s build/regression/last.tsv || fail 'Regression report was not created.'
grep -Fq $'PASS\tand_gate_tb\t' build/regression/last.tsv || fail 'The regression report does not contain a passing and_gate_tb result.'

echo
echo '✓ mqvhdl CI smoke tests passed.'
