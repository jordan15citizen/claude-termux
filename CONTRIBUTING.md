# Contributing

Small, focused patches are welcome. This project stays small on purpose: Python with only its standard library (`sh` where there may be no Python yet), no dependencies beyond what Termux ships plus proot-distro, no telemetry, and no remote scripts other than the official `https://claude.ai/install.sh`.

## One fix per PR

Each PR does one thing. Include all of these in the description:

0. **Mechanism**: class, reversibility and system-library impact (see below).
1. **Symptom**: exactly what the user sees (paste the error text).
2. **Cause**: why it happens.
3. **Source link**: issue, PR, docs or commit supporting the cause.
4. **How to test**: commands, plus the device/Android version/Termux version/Claude Code version you tested on. Say clearly if you could **not** test it on a device.

Also add a row to the README troubleshooting table (symptom -> cause -> fix) and, if you tested on a new device, to the tested-on table.

## Declare the mechanism

Wrapper/env patches and binary/loader edits carry very different risk, so every patch must say which it is, in the PR description and in the header comment of the script:

- **Mechanism class**: (a) wrapper/env/launch-argument change, (b) config or package change, or (c) edit to the Claude Code binary, the dynamic loader, or any system library. Class (c) needs a maintainer's explicit sign-off and a strong reason.
- **Reversible?** Say how to undo it (delete a file, unset a variable, `apt-get remove X`). A patch that cannot be undone without removing the whole Debian container must say so.
- **Touches system libraries?** Yes or no. If it uses `LD_PRELOAD`, `LD_LIBRARY_PATH`, allocator variables, `patchelf` or similar, say so, because the README says the project does none of this by default. The README section "What this changes, and what it doesn't" must be updated in the same PR.

## Adding a patch

Patches are scripts in `patches/`, named `NN-short-description.sh` (for example `20-fix-foo.sh`). They run **inside the Debian container, as root, in name order**, after Claude Code is installed, on every `install.sh` run.

Rules:

- POSIX `sh`, `set -eu`, shellcheck-clean.
- **Idempotent.** Running twice must be harmless. Check state before changing it.
- Only touch the container (`/root`, `/etc`, `/usr/local`). Do not reach out to Termux paths.
- Do not download and execute anything new. If you need a package, use `apt-get install -y` from Debian.
- Start with a comment block: symptom, cause, source link, and when it can be removed.
- Print one `==>`-style line saying what it did, nothing else unless it fails. On a terminal the installer shows a spinner and then "Applying patch NN-name"; your output is only shown if the patch fails.
- The environment includes `CLAUDE_VERSION`. If the patch only applies to some versions, guard on it and say so.

Template:

```sh
#!/bin/sh
# Symptom: ...
# Cause:   ...
# Source:  https://...
# Mechanism: (a) wrapper/env | (b) config/package | (c) binary/loader/library edit
# Reversible: how to undo it
# Touches system libraries: no
# Remove when: ...
set -eu

if [ -e /some/marker ]; then
  exit 0
fi
# ...do the fix...
printf '==> patch NN-name: applied\n'
```

Changes to the program in `claude_termux/` follow the same rules. If you add a failure mode, make `claude_termux/doctor.py` detect it and print the exact fix.

## Checks to run before opening a PR

```sh
python3 test.py
```

It runs every command in a temporary folder with fake `pkg`, `apt-get`, `curl` and `proot-distro`, so it is safe on any machine and leaves your install alone. In Termux it also checks your real install, read-only. It writes `logs/test.log` (everything), `logs/error.log` (failed checks only) and, in Termux, `logs/device.log` (phone and install). Attach them to a bug report or PR; they contain your phone model and folder paths, no logins. It runs shellcheck too if you have it (`pkg install shellcheck`).

If you could not run it on a device, say so in the PR.

## Updating the pin

Changing `DEFAULT_VERSION` in `claude_termux/install.py` needs links to the evidence (release notes or the Bun/Claude Code issues) and a device you tested on. Update the "Why the version is pinned" section of the README in the same PR.
