# Command reference

Run `mqvhdl --help` for the top-level list. Each command accepts `-h` or `--help`.

- [Project setup and inspection](project.md)
- [Build, simulation and regression](build-run.md)
- [Waveform management](waveforms.md)
- [VHDL generation](../generators/index.md)

| Command | Purpose |
| --- | --- |
| `mqvhdl` | Open the interactive TUI |
| `mqvhdl init` | Initialize a project |
| `mqvhdl list` | Inspect project configuration and design units |
| `mqvhdl build` | Analyze and optionally elaborate VHDL |
| `mqvhdl run` | Simulate a testbench and capture waveforms |
| `mqvhdl test` | Run batch regression |
| `mqvhdl generate` | Generate design units and testbench scaffolds |
| `mqvhdl add` | Add signals and processes to managed architectures |
| `mqvhdl wave` | Manage waveform captures and GTKWave sessions |
| `mqvhdl clean` | Remove generated build state |

Examples:

```bash
mqvhdl build --tb and_gate_tb
mqvhdl run --tb and_gate_tb --format ghw --no-open
mqvhdl test --no-wave --fail-fast
mqvhdl wave list
mqvhdl wave info latest
```
