# Terminal interface

Run `mqvhdl` without arguments in an interactive terminal to open the TUI. It is implemented with Python's standard-library `curses` module and uses the same command engine as the CLI.

## Navigation

| Key | Action |
| --- | --- |
| `↑` / `k` | Move up |
| `↓` / `j` | Move down |
| `Enter` | Open or run the selected action |
| `?` | Show key help |
| `g` | Open the generator menu |
| `b` | Open build actions |
| `r` | Open simulation options |
| `t` | Open regression options |
| `w` | Open waveform management |
| `s` | Edit project settings |
| `q` / `Esc` | Quit |

The initial workspace provides project overview, entity/architecture/testbench generation, build, simulation, waveform listing, cleanup and CLI help. Command output is returned to the terminal before the interface resumes.

## Shared behavior

The TUI invokes the existing command engine with argument arrays. It shares the current working directory, project configuration, cache and generated files with direct CLI commands. Use the CLI for options or workflows that are not exposed by the current TUI menu.
