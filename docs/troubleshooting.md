# Troubleshooting

## GHDL is not found

Install GHDL and ensure `ghdl` is available on `PATH`. Check with `ghdl --version`.

## The TUI does not start

The TUI requires Python 3 and an interactive terminal. Check `python3 --version`. When using a non-interactive shell or pipeline, use an explicit CLI command such as `mqvhdl --help` or `mqvhdl build`.

## A build reports an analysis error

Read the source location printed by GHDL, correct the VHDL, then run the same build command again. The cache fingerprints source and dependency contents and does not record a failed analysis as a successful cache entry. Use `mqvhdl clean` if you need to remove all project build state.

## GTKWave does not open

Use `mqvhdl run --no-open` to generate a capture without starting the viewer. Check that GTKWave is installed, or set `wave_open=no` in `.mqvhdl`.

## Need more help?

Open an issue at [github.com/Mquency/mqvhdl/issues](https://github.com/Mquency/mqvhdl/issues) and include the command, GHDL version and relevant error output.
