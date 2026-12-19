# Changelog

All notable changes to **mqvhdl** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/).

## [0.5.0] - 2026-12-19

### Added

- Keyboard-first TUI launched directly by running `mqvhdl` without arguments; the CLI remains available through the same command.
- Modular Bash command engine split into focused runtime modules, with a Python standard-library curses interface.
- `--ports` semicolon-separated entity port syntax, while preserving repeatable `--port` compatibility.
- A `mqvhdl.1` manual page and a GitHub Pages documentation site under `docs/`.
- A dedicated v0.5.0 regression fixture covering multi-port generation, architecture append and build-cache recovery.
- Installer and package-manager support for the complete launcher, engine, module and TUI layout.

### Improved

- Architecture generation now copies only the context-clause block belonging to the selected entity.
- Entity generation rejects duplicate port and generic names before creating a file.
- Build-cache hashing avoids an extra `cut` process per file, and cache-index writes happen once after successful analysis instead of once per changed file.
- Deleted source-file entries are pruned from the build-cache index.
- The development smoke tests execute the checkout directly and do not install mqvhdl.

### Fixed

- Context clauses belonging to earlier design units in a multi-entity source file no longer leak into an appended architecture.
- Corrected cache-index persistence so a failed analysis cannot persist a partially updated index.

### Notes

- Running `mqvhdl` without arguments requires an interactive terminal and Python 3. Non-interactive invocations print CLI help.
- The Arch Linux and Homebrew packages use the checksummed `mqvhdl-0.5.0.tar.gz` asset attached to the GitHub release.

## [0.4.0] - 2026-11-03

### Added

- VHDL entity generation with configurable ports, generics, and context clauses.
- Architecture generation, either in a separate source file or appended to the entity file.
- Package declaration and package-body scaffolding.
- DUT-aware testbench generation with parsed generics and ports, DUT mapping, starter stimulus, optional clock generation, and reset handling for recognized names.
- `mqvhdl add signal` and `mqvhdl add process` helpers for the managed regions of generated architectures.
- Batch regression through `mqvhdl test` and its `mqvhdl regress` alias, with per-test logs and a TSV summary report.
- GHW, VCD, and FST waveform capture formats.
- A waveform index with capture metadata, inspection, and configurable retention.
- GHDL signal-selection profiles that are created on first capture and reused on later runs.
- GTKWave starter sessions with optional initial signal selections.
- Synchronized visual waveform comparison through GTKWave's TwinWave utility.
- Runtime testbench generic overrides, simulation stop-time, and assertion-level options.
- Bash and Zsh tab completion for commands, subcommands, options, and project-aware VHDL/testbench/waveform names.

### Improved

- Existing v0.3.0 projects receive defaults for the new waveform configuration keys and do not require a migration.
- Regression runs avoid opening one GTKWave window per testbench.
- Generated testbench duration values accept spaces between the numeric value and time unit.

### Fixed

- Dependency ordering now places entity declarations before their architectures and package declarations before package bodies, including when design units are split across files.
- `mqvhdl list --help` and `mqvhdl clean --help` now display help safely; unknown `clean` options are rejected instead of being ignored.

### Notes

- Generated testbenches are editable scaffolds, not complete self-checking verification environments. Add design-specific stimulus and assertions.
- TwinWave provides synchronized visual comparison; it does not perform an automated semantic waveform diff.

## [0.3.0]

### Added

- Dependency-ordered builds that analyze only the files needed by selected testbenches.
- Content-hash build caching with invalidation when source dependencies, GHDL, or analysis options change.
- A dedicated `build/` output tree and generated `mqvhdl.lock` file.
- Extended project configuration for VHDL standard and IEEE analysis options.
- Interactive testbench selection, colored terminal output, and command timing.

## [0.2.0]

### Added

- Project initialization and project configuration.
- Entity discovery and project-aware build/run workflow.

## [0.1.0]

### Added

- Initial GHDL and GTKWave command-line workflow.

[0.5.0]: https://github.com/mquency/mqvhdl/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/mquency/mqvhdl/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/mquency/mqvhdl/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/mquency/mqvhdl/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/mquency/mqvhdl/releases/tag/v0.1.0
