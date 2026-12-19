# shellcheck shell=bash
# help
# ─────────────────────────────────────────────

show_version() { printf 'mqvhdl %s\n' "$VERSION"; }

show_init_help() {
  cat <<'HELP'
Usage: mqvhdl init [options]

Options:
  -s, --source-dir <dir>       Source directory (default: src)
  -t, --testbench-dir <dir>    Testbench directory (default: tb)
      --std <87|93|00|02|08|19>  VHDL standard (default: 93)
  -h, --help                   Show this help
HELP
}

show_build_help() {
  cat <<'HELP'
Usage: mqvhdl build [options]

Analyzes only the files needed by the selected testbench(es), in dependency
order, reusing every file that is still valid in the cache.

Options:
  -t, --tb <entity>   Build only the closure of this testbench
  -e, --elaborate     Also elaborate the selected testbench
  -a, --analyze       Analyze only (default behavior)
      --all           Analyze every VHDL file in both directories
  -h, --help          Show this help

Notes:
  * Without --tb, every testbench in the testbench directory is a root.
  * A file is re-analyzed only when its content, one of its dependencies,
    the GHDL version or the configured analysis options (std/ieee/...)
    change.
HELP
}

show_run_help() {
  cat <<'HELP'
Usage: mqvhdl run [options]

Options:
  -t, --tb <entity>       Testbench entity to run
  -o, --output <name>     Waveform basename (default: <testbench>)
      --format <ghw|vcd|fst>  Waveform format (default: .mqvhdl wave_format)
      --stop-time <time>  Stop after e.g. 500ns or 2us
      --assert-level <level>  Stop at note|warning|error|failure (default: failure)
      --no-wave            Do not generate a waveform
      --no-open            Generate waveform but do not launch GTKWave
      --open               Force GTKWave launch
      --no-wave-opt        Disable saved GHDL signal-selection profiles
  -g, --ghw               Shorthand for --format ghw
  -h, --help              Show this help

Notes:
  * GHW is recommended: it preserves all VHDL types.
  * The first run creates build/wave/options/<testbench>.opt with all signals.
  * Generated testbenches carry a stop-time comment which mqvhdl detects.
HELP
}

show_generate_help() {
  cat <<'HELP'
Usage: mqvhdl generate <kind> <name> [options]

Kinds:
  entity <name>       Generate an entity file
  architecture <ent>  Generate an architecture file (default name: rtl)
  tb <entity>         Generate a testbench from the entity's generics and ports
  package <name>      Generate a package specification and body

Options:
  --port name:mode:type[:default]  Add an entity port (repeatable)
  --ports <list>                    Add several ports separated by semicolons
  --generic name:type[:default]     Add an entity generic (repeatable; entity only)
  --generic NAME=VALUE              Override a DUT generic when generating a TB
  --use <clause>                    Add a library/use/context clause to an entity
  --name <name>                    Architecture or testbench name
  --dir <directory>               Output directory
  --file <path>                   Locate the entity in a specific source file
  --append                         Append architecture to the entity's source file
  --duration <time>                Generated testbench duration (default: 1us)
  --clock-period <time>            Auto-clock period (default: 10ns)
  --no-clock                       Do not auto-generate clock signals
  --force                          Overwrite a generated output file

Examples:
  mqvhdl generate entity counter --ports 'clk:in:std_logic;q:out:std_logic_vector(3 downto 0)'
  mqvhdl generate architecture counter --name rtl
  mqvhdl generate architecture counter --name rtl --append
  mqvhdl generate tb counter --clock-period 20ns --duration 2us
  mqvhdl generate tb fifo --generic DEPTH=16
  mqvhdl generate package alu_types
HELP
}

show_add_help() {
  cat <<'HELP'
Usage:
  mqvhdl add signal <architecture-file> "name : type [:= value]"
  mqvhdl add process <architecture-file> [--name <name>] [--sensitivity <signals>]

These commands insert code into the managed declaration/concurrent regions
created by 'mqvhdl generate architecture'.
HELP
}

show_test_help() {
  cat <<'HELP'
Usage: mqvhdl test [options]

Run a batch regression across every testbench in the project, collecting
individual logs and a summary report under build/.

Options:
  -t, --tb <entity>     Run only one testbench
      --format <format> ghw | vcd | fst
      --stop-time <time> Override each testbench's generated/default duration
      --assert-level <level> Set GHDL assertion severity threshold
      --no-wave           Run without waveform output
      --fail-fast         Stop after the first failing testbench
  -h, --help             Show this help

Aliases: mqvhdl regress
HELP
}

show_wave_help() {
  cat <<'HELP'
Usage: mqvhdl wave <action> [options]

Actions:
  list                         List waveform captures, GTKWave sessions and signal profiles
  open [latest|name|file]      Open a capture in GTKWave (loads matching session automatically)
  info [latest|name|file]      Show capture metadata and SHA-256
  compare <wave-a> <wave-b>   Open two captures in synchronized TwinWave
      --separate               Use two separate viewer windows
  session list                List saved GTKWave layouts
  session create [wave]       Create a reusable .gtkw session for a capture
      --name <name>             Session name
      --signal <signal-name>   Add e.g. tb.dut.clk or tb.dut.data[7:0] (repeatable)
      --force                   Replace an existing session
  session remove <name>      Remove a saved session
  options <testbench>          Show GHDL signal-selection profile
      --edit                    Edit the profile with $EDITOR
      --reset                   Delete it; next run discovers every signal again
  prune [--keep N] [--yes]     Preview or remove old waveform captures

Waveform signal profiles:
  GHDL creates build/wave/options/<testbench>.opt on the first run. Edit it to
  restrict which hierarchical signals are recorded; later runs use it via
  --read-wave-opt. GHDL accepts paths and wildcard forms such as /top/**/reset.

GTKWave sessions:
  .gtkw files preserve the displayed signal list, radix, aliases, groups,
  markers and zoom once saved from GTKWave (File → Write Save File).
HELP
}
show_help() {
  cat <<HELP
mqvhdl ${VERSION} — a lightweight VHDL project workflow tool (GHDL + GTKWave)

Usage:
  mqvhdl <command> [options]

Commands:
  init        Initialize a new project
  list        Show configuration, entities and testbench dependency closures
  build       Dependency-ordered, cached analyze (+ optional elaborate)
  run         Build, simulate and capture a waveform
  test        Run all testbenches as a batch regression
  generate    Generate entities, architectures, packages and testbenches
  add         Insert signals/processes into generated architectures
  wave        Manage captures, GTKWave sessions and GHDL signal profiles
  clean       Remove the cache, build outputs and the lock file
  help        Show this help

Project files:
  ${CONFIG_FILE}             Project configuration ('#' comments allowed)
  ${LOCK_FILE}       Generated lock file: state of the last successful build
  ${CACHE_DIR}/     Cache: meta/ (per-file cache), ghdl/ (GHDL libraries)
  ${BUILD_DIR}/              Outputs: wave/ (waveforms), bin/ (elaborated binaries)

Configuration keys (.mqvhdl):
  source_dir=src      Where design sources live
  testbench_dir=tb    Where testbenches live
  std=93              VHDL standard — changing it rebuilds everything
  ieee=standard       standard | synopsys  (--ieee=...)
  relaxed=no          yes adds --relaxed-rules
  fexplicit=no        yes adds -fexplicit
  wave_format=ghw     ghw | vcd | fst (GHW preserves VHDL types)
  wave_open=yes       Auto-launch GTKWave after successful simulation
  wave_keep=20        Retain newest N captures; 0 disables auto-pruning

How builds work:
  * mqvhdl parses entities, packages, configurations, contexts,
    architectures and instantiations to build a dependency graph.
  * Only the files needed by the selected testbench(es) are analyzed,
    in dependency order (chained dependencies are handled).
  * A file is re-analyzed only when its content, one of its dependencies,
    the GHDL version or the analysis options change — everything else is
    reused from the cache.

Run 'mqvhdl <command> --help' for command options.

Examples:
  mqvhdl init
  mqvhdl init -s rtl -t verification --std 08
  mqvhdl list
  mqvhdl build
  mqvhdl build --tb and_gate_tb
  mqvhdl build --elaborate --tb and_gate_tb
  mqvhdl run
  mqvhdl run --tb and_gate_tb --output and_gate
  mqvhdl generate entity counter --port clk:in:std_logic --port q:out:std_logic
  mqvhdl generate tb counter --duration 2us
  mqvhdl test
  mqvhdl wave list
  mqvhdl wave session create latest --name debug --signal counter_tb.s_clk
  mqvhdl clean

Version:
  mqvhdl ${VERSION}
HELP
}

# ─────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────

on_exit() {
  local code=$?
  release_instance_lock
  finish_timer "$code"
}

main() {
  require_bash
  setup_hash
  trap on_exit EXIT

  local cmd="${1:-}"
  if [[ $# -gt 0 ]]; then shift; fi

  case "$cmd" in
    init)   COMMAND_NAME="init";  start_timer; init_project "$@" ;;
    list)   COMMAND_NAME="list";  start_timer; list_project "$@" ;;
    build)  COMMAND_NAME="build"; start_timer; build_project "$@" ;;
    run)      COMMAND_NAME="run";      start_timer; run_simulation "$@" ;;
    test|regress) COMMAND_NAME="test"; start_timer; regress_project "$@" ;;
    generate|gen) COMMAND_NAME="generate"; start_timer; generate_project "$@" ;;
    add)      COMMAND_NAME="add";      start_timer; add_to_design "$@" ;;
    wave)     COMMAND_NAME="wave";     start_timer; wave_command "$@" ;;
    clean)    COMMAND_NAME="clean";    start_timer; clean_project "$@" ;;
    help|-h|--help) show_help ;;
    --version|-v) show_version ;;
    "") show_help ;;
    *)
      error "Unknown command: $cmd"
      hint "Run 'mqvhdl help' to list commands."
      exit 1
      ;;
  esac
}

main "$@"
