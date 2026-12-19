# Contributing to mqvhdl

First off, thank you for considering a contribution to **mqvhdl**! Bug reports,
reproducible test cases, documentation improvements, and focused code changes
are all welcome.

This guide explains how to prepare a development environment, test a change,
and submit it for review.

## Before you start

- Search the existing [issues](https://github.com/mquency/mqvhdl/issues) to see
  whether the problem or feature has already been reported.
- For a substantial change, open an issue first so the proposed behavior and
  scope can be discussed before implementation.
- For security-sensitive reports, follow [SECURITY.md](SECURITY.md) instead of
  opening a public issue.

## Development requirements

| Tool | Required for |
| --- | --- |
| Bash 4.2 or newer | Running mqvhdl and its installer |
| GHDL | Analyzing, elaborating, and simulating VHDL |
| Python 3 | TUI and code-generation helpers |
| `sha256sum` or `shasum` | Build-cache hashing |
| ShellCheck | Shell static analysis |
| Ruby | Checking the Homebrew formula syntax |
| GTKWave | Manually viewing waveform captures; not needed by the headless smoke test |
| TwinWave | Manually comparing two captures; optional |

On Arch Linux, a typical development setup is:

```bash
sudo pacman -S --needed bash ghdl python shellcheck ruby
```

Install GTKWave separately when you want to inspect captures locally.

## Set up a local checkout

```bash
git clone https://github.com/mquency/mqvhdl.git
cd mqvhdl
chmod +x mqvhdl install.sh tests/ci-smoke.sh tests/v05-regression.sh tests/installer-smoke.sh
```

During development, run the repository script directly:

```bash
./mqvhdl --version
./mqvhdl help
./mqvhdl                 # opens the TUI in an interactive terminal
```

You do not need to install your development copy system-wide.

## Run the checks

Before submitting a change, run the checks relevant to it.

### 1. Bash syntax

```bash
bash -n mqvhdl
bash -n libexec/mqvhdl/engine
for file in libexec/mqvhdl/modules/*.sh; do bash -n "$file"; done
bash -n install.sh
bash -n packaging/PKGBUILD
bash -n tests/ci-smoke.sh
bash -n tests/v05-regression.sh
bash -n tests/installer-smoke.sh
```

### 2. ShellCheck

```bash
shellcheck --severity=error mqvhdl libexec/mqvhdl/engine libexec/mqvhdl/modules/*.sh install.sh tests/ci-smoke.sh tests/v05-regression.sh tests/installer-smoke.sh
```

The CI workflow currently treats ShellCheck errors as failures. Please fix
reported errors rather than suppressing a warning globally. A narrowly scoped
annotation is acceptable when a warning is intentional and explained.

### 3. Packaging syntax

```bash
ruby -c packaging/mqvhdl.rb
```

The command above checks Ruby syntax; it does not replace a Homebrew audit or a
real package installation test.

### 4. GHDL integration smoke tests

With GHDL and Python 3 installed, run:

```bash
bash tests/ci-smoke.sh
bash tests/v05-regression.sh
bash tests/installer-smoke.sh
```

The smoke test creates a temporary project outside the repository, exercises
the generators and architecture helpers, analyzes VHDL, simulates a
self-checking AND gate, creates and inspects a waveform/session, and runs a
batch regression. It deletes its temporary project on exit.

The GHDL smoke test is intentionally headless: it does not launch GTKWave or TwinWave.
All test scripts run directly from the checkout; the installer test uses a temporary prefix, so do not install the development copy to your system to test it.

### 5. Test a real project manually

For changes affecting project behavior, also try the relevant commands in a
small project:

```bash
mqvhdl init
mqvhdl list
mqvhdl build --all
mqvhdl build --tb <testbench_entity>
mqvhdl run --tb <testbench_entity> --no-open
mqvhdl test --no-wave
```

For generator changes, check the emitted VHDL with GHDL and verify both valid
and invalid inputs. For waveform changes, check the supported formats and
confirm that existing captures and sessions are not unexpectedly deleted.

## Contribution guidelines

- Keep changes focused. Avoid adding dependencies when an existing Bash, GHDL,
  or Python standard-library solution is sufficient.
- Preserve compatibility with Bash 4.2 or newer.
- Keep generated files deterministic where practical, and do not overwrite a
  user's source file without an explicit force/append option.
- Quote shell variables and paths; handle filenames containing spaces safely.
- Return a non-zero exit status for failed commands and invalid input.
- Keep user-facing command help and the README accurate when CLI behavior
  changes.
- Add or update tests for bug fixes and new behavior.
- Do not commit local caches, waveforms, logs, or generated build output.
- Never include passwords, access tokens, private keys, or other secrets in a
  commit or issue.

## Pull requests

1. Create a branch from the default branch. For example:

   ```bash
   git switch -c fix/short-description
   ```

2. Make the change and add or update relevant tests and documentation.
3. Run the checks above.
4. Commit with a concise message describing the change.
5. Open a pull request against the default branch. Explain the problem, the
   approach, any user-visible behavior changes, and the tests you ran.

If a check cannot be run locally, say so in the pull request rather than
claiming that it passed. GitHub Actions will run the repository CI workflow on
pull requests.

## Bug reports

A useful bug report includes:

- mqvhdl version (`mqvhdl --version`),
- operating system and Bash version,
- GHDL version (`ghdl --version`),
- the command that was run and its complete output,
- a minimal VHDL project or test case that reproduces the problem, and
- what you expected to happen versus what actually happened.

Please remove private or proprietary design information before attaching a
reproducer.

Thank you for helping make mqvhdl better! ❤️
