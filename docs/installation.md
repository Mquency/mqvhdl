# Installation

mqvhdl installs a launcher, its Bash command engine and its Python TUI modules. Python uses only the standard library.

## Requirements

- Bash 4.2 or newer
- Python 3
- GHDL
- `sha256sum` or `shasum`
- GTKWave for opening waveforms; TwinWave is optional for synchronized comparison

Install dependencies with your distribution's package manager. On Arch Linux:

```bash
sudo pacman -S --needed bash python ghdl gtkwave
```

## Installer

```bash
curl -fsSL https://raw.githubusercontent.com/Mquency/mqvhdl/HEAD/install.sh | bash
```

For a local checkout:

```bash
./install.sh
```

The launcher is installed to `PREFIX/bin/mqvhdl`, the command engine to `PREFIX/lib/mqvhdl/engine`, the TUI to `PREFIX/share/mqvhdl/tui`, the manual to `PREFIX/share/man/man1`, and the documentation to `PREFIX/share/doc/mqvhdl`. The default prefix is `~/.local`.

Use `--prefix DIR`, `--system`, `--ref REF`, `--sha256 HEX`, `--add-path`, or `--uninstall` to customize and verify the installation. Run `./install.sh --help` for the complete installer reference.

## Development checkout

You can run the project directly without installing it:

```bash
./mqvhdl --version
./mqvhdl                 # opens the TUI in a terminal
./mqvhdl build --all     # direct CLI use
```
