# Project commands

## Initialize

```bash
mqvhdl init
mqvhdl init --source-dir rtl --testbench-dir verification --std 08
```

Creates `.mqvhdl` and the configured source/testbench directories. Initialization fails if a project configuration already exists.

## List

```bash
mqvhdl list
```

Shows project settings, discovered design units and testbenches, cache status, and dependency closures. The project root is found by searching the current directory and its parents for `.mqvhdl`.

## Clean

```bash
mqvhdl clean
```

Removes the build cache, generated outputs, lock file and stray GHDL/waveform artifacts in the project. It preserves VHDL sources, testbenches and `.mqvhdl` configuration.
