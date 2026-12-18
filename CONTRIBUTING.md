# Contributing

Small, focused patches are welcome. This project stays small on purpose: POSIX `sh`, no dependencies beyond what Termux ships plus proot-distro, no telemetry, and no remote scripts other than the official `https://claude.ai/install.sh`.

## One fix per PR

Each PR does one thing. Include all four of these in the description:

1. **Symptom**: exactly what the user sees (paste the error text).
2. **Cause**: why it happens.
3. **Source link**: issue, PR, docs or commit supporting the cause.
4. **How to test**: commands, plus the device/Android version/Termux version/Claude Code version you tested on. Say clearly if you could **not** test it on a device.

Also add a row to the README troubleshooting table (symptom -> cause -> fix) and, if you tested on a new device, to the tested-on table.

## Adding a patch

Patches are scripts in `patches/`, named `NN-short-description.sh` (for example `20-fix-foo.sh`). They run **inside the Debian container, as root, in name order**, after Claude Code is installed, on every `install.sh` run.

Rules:

- POSIX `sh`, `set -eu`, shellcheck-clean.
- **Idempotent.** Running twice must be harmless. Check state before changing it.
- Only touch the container (`/root`, `/etc`, `/usr/local`). Do not reach out to Termux paths.
- Do not download and execute anything new. If you need a package, use `apt-get install -y` from Debian.
- Start with a comment block: symptom, cause, source link, and when it can be removed.
- Print one `==>`-style line saying what it did, nothing else unless it fails.
- The environment includes `CLAUDE_VERSION`. If the patch only applies to some versions, guard on it and say so.

Template:

```sh
#!/bin/sh
# Symptom: ...
# Cause:   ...
# Source:  https://...
# Remove when: ...
set -eu

if [ -e /some/marker ]; then
  exit 0
fi
# ...do the fix...
printf '==> patch NN-name: applied\n'
```

Changes to `install.sh`, `doctor.sh` or `uninstall.sh` follow the same rules. If you add a failure mode, make `doctor.sh` detect it and print the exact fix.

## Checks to run before opening a PR

```sh
for f in install.sh doctor.sh uninstall.sh lib/*.sh patches/*.sh; do sh -n "$f" && dash -n "$f"; done
shellcheck -s sh install.sh doctor.sh uninstall.sh lib/*.sh patches/*.sh
```

Test logic with stubs for `proot-distro`, `curl` and `apt-get` when you cannot test on a device, and say so in the PR.

## Updating the pin

Changing `DEFAULT_VERSION` in `install.sh` needs links to the evidence (release notes or the Bun/Claude Code issues) and a device you tested on. Update the "Why the version is pinned" section of the README in the same PR.
