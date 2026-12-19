#!/usr/bin/env bash
# Focused v0.5.0 regressions for the modular launcher and generator/cache fixes.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
MQVHDL="$ROOT/mqvhdl"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
fail() { printf '✗ %s\n' "$*" >&2; exit 1; }

[[ -x "$MQVHDL" ]] || fail "launcher missing"
[[ -x "$ROOT/libexec/mqvhdl/engine" ]] || fail "engine module missing"
python3 - "$ROOT/tui/mqvhdl/app.py" <<'PY'
from pathlib import Path
import sys
compile(Path(sys.argv[1]).read_text(encoding="utf-8"), sys.argv[1], "exec")
PY
[[ "$("$MQVHDL" --version)" == "mqvhdl 0.5.0" ]] || fail "version mismatch"
for spec in \
  'init --help' 'list --help' 'build --help' 'run --help' 'test --help' \
  'generate --help' 'generate entity --help' 'generate architecture --help' \
  'generate tb --help' 'generate package --help' 'add --help' \
  'add signal --help' 'add process --help' 'wave --help' 'wave list --help' \
  'wave info --help' 'wave open --help' 'wave compare --help' \
  'wave session --help' 'wave session list --help' 'wave session create --help' \
  'wave session remove --help' 'wave options --help' 'wave prune --help' \
  'regress --help' 'clean --help'; do
  read -r -a args <<< "$spec"
  "$MQVHDL" "${args[@]}" >/dev/null 2>&1 || fail "help path failed: $spec"
done

cd "$WORK"
"$MQVHDL" init --std 08 >/dev/null
python3 - "$MQVHDL" <<'PYTUI'
import fcntl, os, pty, select, signal, struct, subprocess, sys, termios, time
from pathlib import Path
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))
env = dict(os.environ, TERM="xterm-256color")
process = subprocess.Popen([sys.argv[1]], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
output = bytearray()
stage = 0
sent_at = 0.0
deadline = time.monotonic() + 8
while time.monotonic() < deadline and process.poll() is None:
    ready, _, _ = select.select([master], [], [], 0.1)
    if ready:
        try:
            chunk = os.read(master, 16384)
        except OSError:
            break
        if chunk:
            output.extend(chunk)
    if stage == 0 and b"WORKSPACE" in output:
        os.write(master, b"g")
        stage = 1
    elif stage == 1 and b"mqvhdl  /  Generate" in output:
        os.write(master, b"\r")
        stage = 2
    elif stage == 2 and b"Entity name:" in output:
        fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 32, 110, 0, 0))
        os.kill(process.pid, signal.SIGWINCH)
        os.write(master, b"q")
        sent_at = time.monotonic()
        stage = 3
    elif stage == 3 and time.monotonic() - sent_at > 0.15:
        os.write(master, b"\r")
        stage = 4
    elif stage == 4 and b"Ports (semicolon separated name:mode:type)" in output:
        os.write(master, b"\r")
        stage = 5
    elif stage == 5 and b"Generics (semicolon separated name:type[:default])" in output:
        os.write(master, b"\r")
        stage = 6
    elif stage == 6 and b"Context clauses (semicolon separated)" in output:
        os.write(master, b"\r")
        stage = 7
    elif stage == 7 and b"Output directory (blank = configured source directory)" in output:
        os.write(master, b"\r")
        stage = 8
    elif stage == 8 and b"verwrite entity file?" in output:
        os.write(master, b"\r")
        stage = 9
    elif stage == 9 and b"Press Enter to return to mqvhdl" in output:
        os.write(master, b"\r")
        stage = 10
    elif stage == 10 and output.count(b"WORKSPACE") >= 2:
        os.write(master, b"q")
        stage = 11
if process.poll() is None:
    process.kill()
if process.wait() != 0 or stage != 11 or not Path("src/q.vhd").is_file():
    raise SystemExit("TUI prompt, resize, literal-q input, generation, or quit failed")
os.close(master)
PYTUI
"$MQVHDL" generate entity mux2 --ports 'a:in:std_logic;b:in:std_logic;sel:in:std_logic;y:out:std_logic' >/dev/null
"$MQVHDL" generate entity legacy_ports --port 'a:in:std_logic' --port 'y:out:std_logic' >/dev/null
[[ $(grep -c ' : ' src/legacy_ports.vhd) -ge 2 ]] || fail "repeatable --port compatibility failed"
"$MQVHDL" generate architecture mux2 --name rtl --append >/dev/null
grep -Fq 'architecture rtl of mux2 is' src/mux2.vhd || fail "append did not add architecture"
"$MQVHDL" build --all >/dev/null || fail "generated appended architecture did not analyze"

mkdir -p context-fixture
cat > context-fixture/context_units.vhd <<'VHDL'
library ieee;
use ieee.std_logic_1164.all;
use work.alpha_types.all;
entity first_unit is end entity first_unit;

library ieee;
use ieee.std_logic_1164.all
  ;
use work.beta_types.
  all
  ;
entity second_unit is end entity second_unit;
VHDL
"$MQVHDL" generate architecture second_unit --name rtl --file context-fixture/context_units.vhd --append >/dev/null
grep -Fq 'use work.beta_types.all;' context-fixture/context_units.vhd || fail "target entity context was not copied"
[[ $(grep -Fc 'use work.alpha_types.all;' context-fixture/context_units.vhd) -eq 1 ]] || fail "context from a preceding design unit leaked into the appended architecture"
[[ $(grep -Fc 'beta_types' context-fixture/context_units.vhd) -eq 2 ]] || fail "architecture did not receive its own context clause"
[[ $(grep -Fc 'use ieee.std_logic_1164.all;' context-fixture/context_units.vhd) -eq 2 ]] || fail "multiline IEEE context clause was not deduplicated"

if "$MQVHDL" generate entity duplicate --port 'a:in:std_logic' --ports 'a:out:std_logic;b:in:std_logic' >duplicate.log 2>&1; then
  fail "duplicate port names were accepted"
fi
[[ ! -e src/duplicate.vhd ]] || fail "duplicate-port failure left an output file"
if "$MQVHDL" generate entity duplicate_generic --generic 'WIDTH:positive:8' --generic 'width:natural:4' >duplicate-generic.log 2>&1; then
  fail "duplicate generic names were accepted"
fi
[[ ! -e src/duplicate_generic.vhd ]] || fail "duplicate-generic failure left an output file"

cat > src/mux2.vhd <<'VHDL'
library ieee;
use ieee.std_logic_1164.all;
entity mux2 is
  port (a,b,sel : in std_logic; y : out std_logic);
end entity mux2;
architecture rtl of mux2 is
begin
  y <= a when sel = '0' else b;
end architecture rtl;
VHDL
cat > tb/mux2_tb.vhd <<'VHDL'
-- mqvhdl:stop-time=50ns
library ieee;
use ieee.std_logic_1164.all;
entity mux2_tb is end entity;
architecture sim of mux2_tb is
  signal a,b,sel,y : std_logic := '0';
begin
  dut: entity work.mux2 port map(a => a, b => b, sel => sel, y => y);
  process
  begin
    a <= '0'; b <= '1'; sel <= '0'; wait for 10 ns;
    assert y = '0' report "mux select a failed" severity failure;
    sel <= '1'; wait for 10 ns;
    assert y = '1' report "mux select b failed" severity failure;
    wait;
  end process;
end architecture;
VHDL
"$MQVHDL" build --all >/dev/null

sed -i "s/y <= a when sel = '0' else b;/y <= a and ;/" src/mux2.vhd
if "$MQVHDL" build --all >broken.log 2>&1; then fail "invalid VHDL unexpectedly analyzed"; fi
grep -Fq 'Analysis failed' broken.log || fail "missing analysis failure diagnostic"
sed -i "s/y <= a and ;/y <= a when sel = '0' else b;/" src/mux2.vhd
"$MQVHDL" build --all >/dev/null || fail "build did not recover after source correction"

cat > src/unused.vhd <<'VHDL'
entity unused_unit is end entity;
architecture rtl of unused_unit is begin end architecture;
VHDL
"$MQVHDL" build --all >/dev/null || fail "could not index temporary source"
grep -Fq 'src/unused.vhd' .mqvhdl_modules/meta/index || fail "temporary source was not cached"
rm src/unused.vhd
"$MQVHDL" run --tb mux2_tb --no-wave >/dev/null || fail "run failed after source deletion"
if grep -Fq 'src/unused.vhd' .mqvhdl_modules/meta/index; then
  fail "run did not prune deleted source from the cache index"
fi

echo "✓ v0.5.0 regression tests passed."
