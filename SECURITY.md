# Security Policy

The mqvhdl project takes security reports seriously. Please do not publish
sensitive vulnerability details in a public issue or pull request.

## Reporting a vulnerability

Use GitHub's **private vulnerability reporting** for this repository:

1. Open the repository's **Security** tab.
2. Select **Report a vulnerability**.
3. Include the affected mqvhdl version, the relevant file or command, the
   impact, and clear reproduction steps.

Private reporting must be enabled in the repository settings for this option
to appear. If it is unavailable, contact the maintainer through the GitHub
profile associated with the repository. Do not post exploit details publicly.

Please avoid including real credentials, private source code, or personal data
in a report unless absolutely necessary. Use a minimal proof of concept and
redact sensitive values.

## What to include

A useful report should describe:

- the affected version or commit,
- the operating system and relevant dependency versions,
- the command or input that triggers the issue,
- the security impact and any realistic attack prerequisites, and
- a minimal reproduction or proof of concept, where safe to provide.

Examples of in-scope areas include unsafe handling of project paths or input,
unintended file modification/deletion, command execution caused by untrusted
project data, and problems in the installer that could compromise an install.

Vulnerabilities in GHDL, GTKWave, TwinWave, or other third-party dependencies
should also be reported to their respective maintainers. Please report a
mqvhdl-specific security impact here as well when mqvhdl makes the issue
worse.

## Supported versions

The maintainer prioritizes security fixes for the latest release. Users are
encouraged to upgrade to the latest version. Security support for older
releases is not guaranteed.

## Disclosure

Please allow the maintainer reasonable time to investigate and prepare a fix
before disclosing the issue publicly. No fixed response or resolution time is
promised; the reporter will be updated when meaningful information is
available.
