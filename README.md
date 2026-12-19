# mqvhdl

A lightweight VHDL development workflow built around [GHDL](https://github.com/ghdl/ghdl) and [GTKWave](https://gtkwave.sourceforge.net/).

`mqvhdl` provides project initialization, dependency-aware builds, simulation, HDL code generation, automated regression runs, and waveform management through a keyboard-first TUI and a complete command-line interface.

Builds are **dependency-ordered** and **cached**: only the files a testbench actually needs are analyzed, and only when something changed. Version 0.5.0 adds an integrated terminal interface, modular packaging, improved generators, and expanded project documentation.

## Release status

Current release: **v0.5.0**

**Documentation:** [mqvhdl documentation](https://mquency.github.io/mqvhdl/) · [Repository](https://github.com/Mquency/mqvhdl)

## Requirements

* Bash 4.2 or newer
* GHDL
* Python 3 (TUI and code-generation helpers)
* GTKWave (for waveform viewing)
* `twinwave` (optional; used by `mqvhdl wave compare`, usually shipped with GTKWave)
* `sha256sum` or `shasum` (used by the build cache)

## Start mqvhdl

Run `mqvhdl` without arguments inside a terminal to open the interactive workspace. Use the arrow keys or `j`/`k` to move, Enter to select, `g` for generators, `b` for builds, `r` for simulation, `t` for regression, `w` for waveforms, `s` for settings, `?` for key help, and `q` to leave the interface. The TUI calls the same command engine as the CLI, so both interfaces share project files, generators, builds, simulations, and waveform management.

Every CLI command remains available. Use `mqvhdl --help` or `mqvhdl <command> --help` for command reference. When standard input or output is not a terminal, invoking `mqvhdl` without arguments prints command help.

## Installation

`mqvhdl` is a small package containing a Bash command engine and a Python standard-library TUI. The installer places the `mqvhdl` launcher on your `PATH` and its runtime modules under the selected prefix.

### 1. Install the dependencies

`mqvhdl` wraps GHDL and GTKWave, so they must be present on the system:

| Platform | Command |
| --- | --- |
| Debian / Ubuntu | `sudo apt install ghdl gtkwave python3` |
| Fedora | `sudo dnf install ghdl gtkwave python3` |
| Arch Linux | `sudo pacman -S ghdl gtkwave python` |
| openSUSE | `sudo zypper install ghdl gtkwave python3` |
| Alpine | `apk add ghdl gtkwave bash python3` |
| macOS (Homebrew) | `brew install ghdl gtkwave bash python` |

Notes:

* **macOS** ships `/bin/bash` 3.2, but `mqvhdl` requires Bash ≥ 4.2 — install `bash` with Homebrew (included above) and make sure Homebrew's `bin` directory precedes `/bin` in `PATH`.
* `sha256sum` or `shasum` is required by the build cache; both are present on virtually every system.
* GTKWave is needed to open waveform captures. You can still simulate and create captures without opening GTKWave by using `mqvhdl run --no-open` (or setting `wave_open=no`). `mqvhdl run --no-wave` disables waveform generation entirely.
* Python 3 is required for the interactive TUI and code generation. All Python components use the standard library.
* `twinwave` is only needed for synchronized waveform comparison.

### 2. Install mqvhdl

**Quick install (recommended)**

```bash
curl -fsSL https://raw.githubusercontent.com/mquency/mqvhdl/HEAD/install.sh | bash
```

The installer downloads the complete source archive, validates the launcher, engine modules, TUI and manual page before installing anything, installs the launcher and runtime files under `~/.local`, installs Bash and Zsh completions, checks runtime dependencies, and warns you if the install directory is not on `PATH`.

Pin a specific release:

```bash
curl -fsSL https://raw.githubusercontent.com/mquency/mqvhdl/HEAD/install.sh | bash -s -- --ref v0.5.0
```

**From a local clone**

```bash
git clone https://github.com/mquency/mqvhdl
cd mqvhdl
./install.sh                  # user install → ~/.local/bin
sudo ./install.sh --system    # system-wide  → /usr/local/bin
```

**Manual install**

Install the launcher and its modules together. The installer handles the correct layout; package maintainers can follow `packaging/PKGBUILD` as the reference.

**Installer options**

| Option | Description |
| --- | --- |
| `--prefix <dir>` | Install to `<dir>/bin/mqvhdl` (default: `~/.local`) |
| `--system` | Install to `/usr/local/bin` (uses `sudo` when needed) |
| `--ref <ref>` | Install a specific tag or branch instead of the latest release |
| `--add-path` | Add the install directory to your shell rc file when it is missing from `PATH` |
| `--no-check-deps` | Skip the advisory dependency checks |
| `--sha256 <hex>` | Verify the downloaded source archive against its SHA-256 digest |
| `--uninstall` | Remove the launcher, runtime modules, manual, docs and installed shell completions |

**Package managers**

Ready-to-use packaging files ship in the repository under `packaging/`:

* **Arch Linux** — `packaging/PKGBUILD`: build and install with `makepkg -si`, or publish it to the AUR.
* **macOS (Homebrew)** — `packaging/mqvhdl.rb`: install directly with `brew install ./packaging/mqvhdl.rb`, or host it in your own tap.

### Shell completion

mqvhdl includes Bash and Zsh completion definitions. They complete top-level commands, subcommands, options, VHDL standard and waveform-format values, and project-aware names such as testbenches, source entities, waveform captures, and GTKWave sessions.

The installer places the completion files alongside the selected installation prefix:

| Shell | Default user-install location |
| --- | --- |
| Bash | `~/.local/share/bash-completion/completions/mqvhdl` |
| Zsh | `~/.local/share/zsh/site-functions/_mqvhdl` |

**Bash**

Install and enable the `bash-completion` package for your distribution. On Arch Linux:

```bash
sudo pacman -S bash-completion
```

Most distributions load the completion file automatically in interactive Bash shells. To test it immediately, you can source it manually:

```bash
source ~/.local/share/bash-completion/completions/mqvhdl
```

**Zsh**

Add the user completion directory to `fpath` in `~/.zshrc`, before calling `compinit`:

```zsh
fpath=(~/.local/share/zsh/site-functions $fpath)
autoload -Uz compinit && compinit
```

Restart the shell or reload the configuration. If Zsh has cached its completion index, rebuild it once:

```zsh
rm -f ~/.zcompdump
compinit
```

For a custom `--prefix`, replace `~/.local/share` with `<prefix>/share`. System package managers install completions into their standard completion directories. For Homebrew, run `brew completions link` if the new definitions are not yet linked into the active shell completion directories. The installer also removes its completion files when run with `--uninstall`.

**Manual installation**

If you installed the package manually, copy or source the files from `completions/` yourself. For Bash, source `completions/mqvhdl.bash`; for Zsh, install `completions/_mqvhdl` into a directory on `fpath`.

### 3. Make sure the install directory is on `PATH`

`~/.local/bin` is on `PATH` by default on most modern distributions. If `mqvhdl --version` is "command not found" after installing, add it:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

zsh users: append the same line to `~/.zshrc` instead. The installer detects this situation and can fix it for you with `--add-path`.

### 4. Verify

```bash
mqvhdl --version      # → mqvhdl 0.5.0
mqvhdl help
ghdl --version        # GHDL itself, as mqvhdl will use it
```

Then, in a scratch directory, `mqvhdl init` should create a project (see [Project Structure](#project-structure)).

### Upgrade

Re-running the installer replaces the previous installation in place:

```bash
curl -fsSL https://raw.githubusercontent.com/mquency/mqvhdl/HEAD/install.sh | bash
```

or, from a clone:

```bash
git pull && ./install.sh
```

Existing projects need no migration; caches and lock files are versioned and invalidate automatically when the tool or GHDL changes. Run `mqvhdl clean` inside a project if you ever want to force a full rebuild.

### Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/mquency/mqvhdl/HEAD/install.sh | bash -s -- --uninstall
```

Use the installer to remove the complete package, including its man page,
documentation and shell completions.

Per-project caches and outputs (`.mqvhdl_modules/`, `build/`, `mqvhdl.lock`) are not touched by the uninstaller — remove them from each project with `mqvhdl clean` if desired.

## Project Structure

A project initialized with `mqvhdl init` uses the following structure by default:

```text
project/
├── .mqvhdl
├── src/
│   └── *.vhd
└── tb/
    └── *.vhd
```

As you build and simulate, generated output trees and a lock file are added:

```text
project/
├── .mqvhdl
├── mqvhdl.lock
├── src/
│   └── *.vhd
├── tb/
│   └── *.vhd
├── .mqvhdl_modules/
│   ├── meta/        cache index, elaboration records, GHDL version
│   └── ghdl/        GHDL working library
└── build/
    ├── bin/         elaborated testbench binaries (compiled backends)
    ├── logs/        individual regression logs
    ├── regression/  last regression summary (TSV)
    └── wave/
        ├── *.ghw / *.vcd / *.fst  waveform captures
        ├── index.tsv              capture metadata index
        ├── options/               GHDL signal-selection profiles
        └── sessions/              GTKWave .gtkw sessions
```

* `.mqvhdl_modules/` — the build cache (safe to delete; it is rebuilt on demand)
* `build/` — generated outputs
* `mqvhdl.lock` — lock file describing the last successful build
* `build/logs/` and `build/regression/` — test logs and the most recent batch report
* `build/wave/` — captures, capture index, signal-selection profiles, and GTKWave sessions

## Configuration

The `.mqvhdl` file contains the project configuration. Blank lines and `#` comments are allowed:

```ini
# Directories (relative to the project root)
source_dir=src
testbench_dir=tb

# VHDL standard
std=93

# IEEE library implementation
ieee=standard

# Relax LRM rules
relaxed=no

# Give priority to explicit component binding
fexplicit=no

# Waveform format: ghw (full VHDL types), vcd, or fst
wave_format=ghw

# Open GTKWave after a successful simulation: yes / no
wave_open=yes

# Retain the newest N captures; 0 disables automatic pruning
wave_keep=20
```

| Key | Values | Default | Effect / GHDL flag |
| --- | --- | --- | --- |
| `source_dir` | any path | `src` | — |
| `testbench_dir` | any path | `tb` | — |
| `std` | `87` `93` `00` `02` `08` `19` | `93` | `--std=...` |
| `ieee` | `standard` `synopsys` `none` | `standard` | `--ieee=...` |
| `relaxed` | `yes` / `no` | `no` | `--relaxed-rules` |
| `fexplicit` | `yes` / `no` | `no` | `-fexplicit` |
| `wave_format` | `ghw` / `vcd` / `fst` | `ghw` | Selects the default waveform format |
| `wave_open` | `yes` / `no` | `yes` | Opens GTKWave after a successful simulation |
| `wave_keep` | non-negative integer | `20` | Number of newest captures to retain; `0` disables automatic pruning |

Unknown keys produce a warning; invalid values are an error. Changing any of `std`, `ieee`, `relaxed`, or `fexplicit` — or upgrading GHDL — invalidates the build cache and triggers a rebuild. The waveform settings control capture and viewer behavior, not VHDL analysis.

All commands locate the project root by searching for `.mqvhdl` in the current directory and its parents, so they can be run from anywhere inside the project.

Existing v0.4.0 and earlier projects remain compatible. The waveform configuration keys (`wave_format`, `wave_open`, and `wave_keep`) receive defaults when they are absent; no manual project migration is required.

## Commands

Run `mqvhdl help` or `mqvhdl <command> --help` for the complete option list of each command.

### Initialize a project

```bash
mqvhdl init
```

Use custom directories:

```bash
mqvhdl init -s rtl -t verification
```

Choose the VHDL standard at creation time:

```bash
mqvhdl init -s rtl -t verification --std 08
```

### List project entities

```bash
mqvhdl list
```

Shows the configuration, the cache status, every discovered entity, package, configuration and context, and — for each testbench — the set of files its build depends on.

### Build

`mqvhdl build` resolves the dependency graph of the selected testbenches, then analyzes **only those files, in dependency order**, reusing everything that is still valid in the cache.

Build what all testbenches need:

```bash
mqvhdl build
```

Build what a single testbench needs:

```bash
mqvhdl build --tb and_gate_tb
```

Analyze every VHDL file in both directories:

```bash
mqvhdl build --all
```

Also elaborate a testbench:

```bash
mqvhdl build --elaborate --tb and_gate_tb
```

With `--elaborate` and a single testbench, the testbench is selected automatically.

| Option | Description |
| --- | --- |
| `-t`, `--tb <entity>` | Build only the dependency closure of this testbench |
| `-e`, `--elaborate` | Also elaborate the selected testbench |
| `-a`, `--analyze` | Analyze only (default) |
| `--all` | Analyze every VHDL file in both directories |

By default, files that no testbench depends on are not built at all. Use `--all` when you want a full analysis (e.g. while developing a library package).

A typical build run:

```text
  [1/3] analyze     src/and_gate.vhd
  [2/3] cached      src/mid_level.vhd
  [3/3] analyze     tb/and_gate_tb.vhd

✓ Analyzed 2, reused 1 (3 files).
```

### Generate design units and testbenches (v0.5.0)

The `generate` command creates common VHDL boilerplate in the configured source or testbench directory. Generated files are not overwritten unless `--force` is supplied.

Generate an entity with ports and generics:

```bash
mqvhdl generate entity counter \
  --generic WIDTH:positive:8 \
  --ports 'clk:in:std_logic;rst_n:in:std_logic;en:in:std_logic;q:out:std_logic_vector(WIDTH-1 downto 0)'
```

The `--ports` alias accepts a semicolon-separated list, and `--port` remains repeatable for compatibility. Duplicate port and generic names are rejected before a file is written.

Generate an architecture in a separate file (`src/counter_rtl.vhd` by default), or append it to the entity's source file:

```bash
mqvhdl generate architecture counter --name rtl
mqvhdl generate architecture counter --name rtl --append
```

Generate a package specification and body:

```bash
mqvhdl generate package counter_types
```

The `--dir` option changes the output directory. For architecture generation, `--file` can be used to locate the entity in a specific source file. `--use` adds a library, use, or context clause to a generated entity. See `mqvhdl generate --help` for all options.

#### DUT-aware testbench generation

`generate tb` reads an entity's generic and port declarations and creates a testbench scaffold with matching signals, a DUT instance, generic/port maps, and starter stimulus where the port type is recognized:

```bash
mqvhdl generate tb counter --clock-period 20ns --duration 2us
mqvhdl build --tb counter_tb
mqvhdl run --tb counter_tb
```

For example, when `src/and_gate.vhd` already declares an `and_gate` entity, create and run its starter testbench with:

```bash
mqvhdl generate tb and_gate --duration 40ns
mqvhdl build --tb and_gate_tb
mqvhdl run --tb and_gate_tb
```

This creates `tb/and_gate_tb.vhd` by default. It maps the DUT ports and provides starter input stimulus. Extend that stimulus to cover all four AND-gate input combinations (`00`, `01`, `10`, and `11`) and add assertions for the expected output; the generator does not infer the DUT's truth table.

Common clock port names are detected and receive a clock driver. Common reset names receive a simple reset-release driver. Generic values can be overridden during generation with `--generic NAME=VALUE`; `--no-clock` disables automatic clock generation, and `--name` changes the generated testbench entity name.

**Important:** a generated testbench is a starting scaffold, not a complete self-checking testbench. Add directed test vectors and expected-output assertions yourself. The generator does not infer the correct behavior of your DUT. Custom enumeration or record inputs may be left as TODOs, and unconstrained array ports are rejected because a testbench signal needs a known range. Review the generated VHDL and let GHDL validate it.

### Add signals and processes to a generated architecture

`mqvhdl add` inserts declarations and process templates into the managed regions of an architecture created by `mqvhdl generate architecture`:

```bash
mqvhdl add signal src/counter_rtl.vhd \
  "count : unsigned(7 downto 0) := (others => '0')"

mqvhdl add process src/counter_rtl.vhd \
  --name counting --sensitivity clk,rst_n
```

The generated process contains a TODO body for you to implement. The target file must contain the managed markers created by `generate architecture`. See `mqvhdl add --help` for syntax.

### Run

Run a specific testbench:

```bash
mqvhdl run --tb and_gate_tb
```

Generate a named waveform:

```bash
mqvhdl run --tb and_gate_tb --output and_gate
```

Waveforms are written to `build/wave/<name>.ghw`, and GTKWave is opened automatically when a display is available.

Run without generating a waveform:

```bash
mqvhdl run --tb and_gate_tb --no-wave
```

Generate a VCD or FST capture, choose a stop time, or keep the capture without opening GTKWave:

```bash
mqvhdl run --tb and_gate_tb --format vcd
mqvhdl run --tb and_gate_tb --format fst --stop-time 2us
mqvhdl run --tb and_gate_tb --no-open
```

Override a testbench generic at simulation time:

```bash
mqvhdl run --tb counter_tb --generic WIDTH=16
```

**Testbench selection**

* With exactly one testbench, `mqvhdl run` selects it automatically.
* With several testbenches and no `--tb`, an interactive menu is shown. The menu also reminds you that `--tb` skips it:

```text
! Multiple testbenches found — pick one:

   1)  and_gate_tb    (tb/and_gate_tb.vhd)
   2)  or_gate_tb     (tb/or_gate_tb.vhd)

→ Tip: 'mqvhdl run --tb <entity>' (or 'build --tb') skips this menu.

Select testbench [1-2]:
```

* In non-interactive shells, `--tb` is required.

`mqvhdl run` builds first (with the same dependency ordering and caching as `mqvhdl build`), elaborates, and only then simulates. Nothing that is already cached is repeated.

| Option | Description |
| --- | --- |
| `-t`, `--tb <entity>` | Testbench entity to run |
| `-o`, `--output <name>` | Waveform name (default: testbench name) |
| `--no-wave` | No waveform, no GTKWave |
| `--format <ghw|vcd|fst>` | Select waveform format (default: `.mqvhdl` `wave_format`) |
| `--stop-time <time>` | Stop simulation after a time such as `500ns` or `2us` |
| `--assert-level <level>` | GHDL assertion threshold: `note`, `warning`, `error`, `failure`, or `none` |
| `--generic NAME=VALUE` | Override a testbench generic |
| `--no-open` / `--open` | Do not open / force opening GTKWave |
| `--no-wave-opt` | Do not use or create the saved GHDL signal-selection profile |
| `-g`, `--ghw` | Shorthand for `--format ghw` |

### Automated regression (`test` / `regress`)

Run each testbench in the configured testbench directory and collect a summary:

```bash
mqvhdl test
```

Run only one testbench or customize the batch run:

```bash
mqvhdl test --tb counter_tb
mqvhdl test --format fst --stop-time 5us --assert-level error
mqvhdl test --no-wave --fail-fast
```

`mqvhdl regress` is an alias for `mqvhdl test`. Each testbench gets an individual log under `build/logs/`; the latest tab-separated report is written to `build/regression/last.tsv`. The command exits with a failure status if any testbench fails. Batch runs do not open a GTKWave window for every testbench.

### Waveform management

The project-local waveform library was introduced in v0.4.0. GHW is the default and preserves richer VHDL type information; VCD and FST are also supported.

List captures, inspect metadata, or open a capture:

```bash
mqvhdl wave list
mqvhdl wave info latest
mqvhdl wave open latest
```

Create a reusable GTKWave session with an initial set of signals:

```bash
mqvhdl wave session create latest --name counter-debug \
  --signal counter_tb.dut_i.s_clk \
  --signal 'counter_tb.dut_i.s_q[7:0]'

mqvhdl wave open latest --session counter-debug
mqvhdl wave session list
mqvhdl wave session remove counter-debug
```

A `.gtkw` session stores GTKWave's signal list and, after it is saved from GTKWave, can preserve radix choices, groups, aliases, markers, and layout/zoom state. To persist layout changes made in the GUI, use **File → Write Save File** in GTKWave. `mqvhdl` creates the starter session; GTKWave remains the layout editor.

GHDL signal-selection profiles are created on the first simulation run at `build/wave/options/<testbench>.opt`. They control which hierarchical signals are recorded on subsequent runs and can be viewed, edited, or reset:

```bash
mqvhdl wave options counter_tb
mqvhdl wave options counter_tb --edit
mqvhdl wave options counter_tb --reset
```

GHDL accepts hierarchical paths and wildcard selectors in these profiles. Consult the GHDL manual for the exact syntax supported by your installed version.

Compare two waveform captures with synchronized time and horizontal zoom using GTKWave's TwinWave viewer:

```bash
mqvhdl wave compare baseline final
mqvhdl wave compare baseline final --separate
```

This is a synchronized visual comparison, **not** an automated semantic waveform-diff or assertion engine. The `twinwave` executable and a graphical desktop session are required.

Preview capture cleanup, then confirm deletion:

```bash
mqvhdl wave prune --keep 10        # preview only
mqvhdl wave prune --keep 10 --yes  # remove older captures
```

The `wave_keep` configuration key automatically retains the newest N captures after each successful capture; set it to `0` to disable automatic pruning. Waveform captures are indexed in `build/wave/index.tsv`.

### Clean

Remove the cache, build outputs, the lock file, and any stray GHDL artifacts (`*.cf`, `*.o`) or waveforms (`*.ghw`, `*.vcd`, `*.fst`, `*.gtkw`) left in the project:

```bash
mqvhdl clean
```

## Output

Every command ends with a summary line:

```text
✓ build completed in 1.87s
```

Output is colored when attached to a terminal; set `NO_COLOR` to disable it.

## How builds work

### Dependency resolution

`mqvhdl` parses the VHDL sources (comments stripped, matched case-insensitively) to build a dependency graph. It recognizes:

* `entity`, `architecture`, `package`, `package body`, `configuration` and `context` declarations
* `use work.<pkg>`, `context work.<ctx>` and package instantiation (`is new work.<pkg>`)
* direct entity instantiation (`entity work.<ent>`) and configurations
* component/entity instantiations (`label : unit`) — using VHDL's default binding rule, where component `foo` binds to `entity work.foo`

From this graph:

* Files are analyzed in dependency order, so chained dependencies (`and_gate_tb → top_level → mid_level → and_gate`) always work.
* Entity declarations are analyzed before their architectures, and package declarations before their package bodies, including when those units are split across files.
* Architectures and package bodies that live in separate files from their entity/package are pulled into the build automatically.
* Circular dependencies are detected and reported as a path.
* Only the `work` library is resolved; references to other libraries are left to GHDL.

The resolution deliberately over-approximates: a spurious dependency only costs an extra analysis, never a wrong build.

### Build cache

The cache lives in `.mqvhdl_modules/`. For every analyzed file, `meta/index` stores:

* the file's content hash,
* a signature of all analysis options (`std`, `ieee`, `relaxed`, `fexplicit`, GHDL version, mqvhdl version),
* its resolved dependency list,
* the content hashes those dependencies had at build time.

A file is **reused** only when all four still match. It is rebuilt when its own content changes, when any dependency changes (transitively up the whole chain), when the analysis options or the GHDL version change — or because the configured VHDL standard changed. Otherwise GHDL is not even invoked.

* GHDL's own library files are kept in `.mqvhdl_modules/ghdl` (`--workdir`) and are wiped automatically when the GHDL version changes.
* Elaborations are cached per testbench; with compiled GHDL backends the binary is copied to `build/bin/`. (The mcode backend produces no binary; `mqvhdl run` falls back to `ghdl -r`.)
* The cache index is written after a successful dependency closure. A failed analysis leaves the previous index intact, so the next run safely rechecks changed files without requiring `mqvhdl clean`.

### Lock file

After each successful analysis, `mqvhdl.lock` is regenerated. It records the tool and GHDL versions, the effective configuration, and every file's hash, declarations and dependency list. It is intended for inspection and reproducibility checks — do not edit it.

### One instance at a time

`mqvhdl` holds a PID lock in `.mqvhdl_modules/` while it works, so two concurrent invocations cannot corrupt the shared GHDL library.

## Example

Given:

```text
project/
├── .mqvhdl
├── src/
│   └── and_gate.vhd
└── tb/
    └── and_gate_tb.vhd
```

A typical workflow is:

```bash
mqvhdl list
mqvhdl build
mqvhdl run --tb and_gate_tb
```

The waveform is written to `build/wave/and_gate_tb.ghw` and opened with GTKWave (it can also be opened manually with `gtkwave build/wave/and_gate_tb.ghw`). The capture is registered in the waveform index and can be managed with `mqvhdl wave list`.

Even if the testbench sits on top of a chain of design units — `and_gate_tb → top_level → mid_level → and_gate` — `mqvhdl build` analyzes them in the correct order, and a second run rebuilds only the files that actually changed.

## Versioning

`mqvhdl` uses Git tags for releases.

Release history:

* `v0.1.0` — Initial GHDL/GTKWave workflow
* `v0.2.0` — Project initialization, configuration, entity discovery, and project-aware build/run workflow
* `v0.3.0` — Dependency-ordered minimal builds, content-hash build cache, `build/` output tree, `mqvhdl.lock`, extended configuration, interactive testbench selection, colored output, and command timing
* `v0.4.0` — HDL code generators, DUT-aware testbench scaffolding, architecture helpers, automated regression runs, GHW/VCD/FST capture formats, waveform indexing and retention, GHDL signal-selection profiles, reusable GTKWave sessions, TwinWave comparison, and Bash/Zsh tab completion
* `v0.5.0` — Modular command engine, integrated keyboard-first TUI, multi-port entity generation, safer architecture context handling, improved cache performance, manual page, expanded documentation site, and package-aware installation

## License

`mqvhdl` is licensed under the [MIT License](LICENSE).
