# Build, simulation and regression

## Build

```bash
mqvhdl build
mqvhdl build --tb counter_tb
mqvhdl build --all
mqvhdl build --elaborate --tb counter_tb
```

The default build analyzes the dependency closure of selected testbenches. `--all` analyzes every VHDL file in the configured source and testbench directories. `--elaborate` also elaborates the selected testbench.

The cache fingerprints source contents, dependency contents, analysis options, the GHDL version and the mqvhdl version. A failed analysis does not update the cache index. Correct the source and rerun the same command; `mqvhdl clean` is available when you need to remove all generated state.

## Run

```bash
mqvhdl run --tb counter_tb
mqvhdl run --tb counter_tb --stop-time 2us --format ghw
mqvhdl run --tb counter_tb --generic WIDTH=16 --no-open
mqvhdl run --tb counter_tb --no-wave
```

Useful options include `--tb`, `--stop-time`, `--format`, `--output`, `--generic`, `--assert-level`, `--no-wave`, `--no-open` and `--no-wave-opt`.

## Regression

```bash
mqvhdl test
mqvhdl test --tb counter_tb --no-wave
mqvhdl test --no-wave --fail-fast
```

Regression runs execute selected or discovered testbenches and write individual logs under `build/logs/` and a TSV summary to `build/regression/last.tsv`. `mqvhdl regress` is an alias for `mqvhdl test`.
