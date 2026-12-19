#!/usr/bin/env bash
# Stage the package under a temporary prefix; never install into the host environment.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
PREFIX="$(mktemp -d)"
trap 'rm -rf "$PREFIX"' EXIT
fail() { printf '✗ %s\n' "$*" >&2; exit 1; }

"$ROOT/install.sh" --prefix "$PREFIX" --no-check-deps >/dev/null
[[ -x "$PREFIX/bin/mqvhdl" ]] || fail "launcher was not installed"
[[ -x "$PREFIX/lib/mqvhdl/engine" ]] || fail "engine was not installed"
[[ -s "$PREFIX/lib/mqvhdl/modules/generate.sh" ]] || fail "engine modules were not installed"
[[ -s "$PREFIX/share/mqvhdl/tui/mqvhdl/app.py" ]] || fail "TUI module was not installed"
[[ -s "$PREFIX/share/man/man1/mqvhdl.1" ]] || fail "manual page was not installed"
[[ -s "$PREFIX/share/doc/mqvhdl/index.md" ]] || fail "documentation was not installed"
[[ -s "$PREFIX/share/doc/mqvhdl/README.md" ]] || fail "README was not installed"
[[ -s "$PREFIX/share/licenses/mqvhdl/LICENSE" ]] || fail "license was not installed"
[[ "$("$PREFIX/bin/mqvhdl" --version)" == "mqvhdl 0.5.0" ]] || fail "installed launcher version mismatch"
"$PREFIX/bin/mqvhdl" </dev/null >"$PREFIX/help.txt"
grep -Fq 'Usage:' "$PREFIX/help.txt" || fail "non-interactive launcher did not print help"

python3 - "$PREFIX/bin/mqvhdl" <<'PY'
import fcntl, os, pty, select, struct, subprocess, sys, termios, time
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))
process = subprocess.Popen([sys.argv[1]], stdin=slave, stdout=slave, stderr=slave,
                           env=dict(os.environ, TERM="xterm-256color"))
os.close(slave)
output = bytearray()
sent_quit = False
deadline = time.monotonic() + 5
while time.monotonic() < deadline and process.poll() is None:
    ready, _, _ = select.select([master], [], [], 0.1)
    if ready:
        try:
            chunk = os.read(master, 16384)
        except OSError:
            break
        if chunk:
            output.extend(chunk)
            if not sent_quit and b"WORKSPACE" in output:
                os.write(master, b"q")
                sent_quit = True
if process.poll() is None:
    process.kill()
if process.wait() != 0 or not sent_quit:
    raise SystemExit("installed TUI failed to launch or exit")
os.close(master)
PY

"$ROOT/install.sh" --prefix "$PREFIX" --uninstall >/dev/null
for path in bin/mqvhdl lib/mqvhdl share/mqvhdl share/man/man1/mqvhdl.1 share/doc/mqvhdl share/licenses/mqvhdl; do
  [[ ! -e "$PREFIX/$path" ]] || fail "uninstall left $path behind"
done

echo "✓ staged installer, installed TUI, and uninstall tests passed."
