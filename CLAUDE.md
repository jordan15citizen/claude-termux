# CLAUDE.md: instructions for Claude Code sessions in this repo

claude-termux is a small open-source installer for Claude Code on Android (Termux + proot-distro Debian). Read README.md and CONTRIBUTING.md first. This file is the short version of what matters, plus what is easy to get wrong.

## Layout

- `install.sh`: POSIX sh, runs in Termux. Preflight, installs proot-distro and Debian only if missing, binds `lib/distro-setup.sh` at `/mnt` and runs it in Debian, writes the launcher with printf, records the pin in `$PREFIX/etc/claude-termux.conf`.
- `lib/distro-setup.sh`: runs INSIDE Debian as root. apt packages, official Claude installer, then `patches.d/*.sh`.
- `patches/NN-name.sh`: contributed fixes (empty for now). See CONTRIBUTING.md.
- `lib/claude-here.in`, `lib/claude-termux.in`: templates `install.sh` fills with sed (`@PREFIX@` etc.) into `$PREFIX/bin`. All launchers carry the marker `claude-termux launcher`, which doctor/uninstall look for. `install.sh` also copies the scripts to `$PREFIX/share/claude-termux/`.
- `style.sh` (Termux side, also styles Termux's own bash/zsh via `pkg`) and `lib/style-distro.sh` (inside Debian), with assets `lib/style-shell.sh`, `lib/style-starship.toml`, `lib/style-colors-catppuccin-mocha.properties`: the opt-in `claude-termux style` feature. Config/package changes only, one marked block in Debian's `~/.bashrc`, reversible by `style undo`. The shell aliases must stay skipped when `CLAUDECODE` is set.
- `lib/menu.sh`: `gum` menu behind `claude-termux menu` and plain `claude-termux` on a tty. It only calls the launcher's own commands; keep it free of logic that belongs in them. `update` and `uninstall` exit the menu afterwards because they rewrite or remove the running files.
- CLI naming: commands are plain words with dashless short forms (`up`, `dv`); dashes are only for flags (`--help`, `--version`, `--changelog`). Keep it that way.
- `doctor.sh`, `device.sh`, `uninstall.sh`: install diagnostics, phone summary and removal. All are standalone, so a constant like the rootfs path is duplicated on purpose.

## Hard rules (from the maintainer)

1. **Ask before publishing.** Do not create a GitHub repo, push, open a PR, or publish anything without the user's explicit yes in this session. Local commits are fine only when asked.
2. **Only claim what was tested.** Label anything not run on a real Termux device as unverified, in docs and in your replies. Current status: partly seen on the maintainer's phones, the rest stub-tested only (see "Unverified assumptions" below); shellcheck has never run (binary download was blocked).
3. **No telemetry.** The only remote script we execute is `https://claude.ai/install.sh`, and the README explains that `curl | bash`. No other fetch-and-run.
4. **Few dependencies, all tiny.** Beyond what Termux ships: proot-distro, and `gum` for the menu (the maintainer approved it 2026-12-20 and tweaked it to fit a Redmi Note 9; it replaced `dialog`, which looked bad). Ask before adding anything else.
5. **Never print, log or ask for credentials.** `gh` stores its token in plain text in `~/.config/gh/hosts.yml`; never `cat` it or commit it.
6. **Do not use the user's real email.** Commits use the GitHub noreply address, configured locally in this repo (`git config user.email`). Do not put any email address in files.
7. **Keep it small.** One fix per change, POSIX sh only (no bashisms, no `local`, no `[[ ]]`), idempotent, shellcheck-clean.

## The version pin (re-check, do not assume)

`DEFAULT_VERSION="2.1.355"` in `install.sh`. The pin exists because Claude Code 2.1.347+ bundles Bun 1.5.0, which panics on arm64 under PRoot (`malloc: pointer is not the start of an allocated block`) in at least 2.1.347 to 2.1.353. `claude --version` still works; the crash appears in a session. The known-good fallback is 2.1.346 (Bun 1.4.6).

- Bun issue oven-sh/bun#50912 (closed 2026-12-16, fix PR #50809, commit 07641907c47). Claude Code issue anthropics/claude-code#117449 (open).
- On 2026-12-18 the fix was merged in Bun but in no released Claude Code build: 2.1.349 still bundled Bun 1.5.0, 2.1.352 was reported crashing, 2.1.353 (npm `latest`) unreported by others. On 2026-12-19 the maintainer reported 2.1.353 not working on their phone (their word, no log), so the pin stayed at 2.1.346.
- On 2026-12-22 the maintainer reported 2.1.355 (npm `latest`) working on their phone and asked for the pin to move to it (0.8.0). A session ran on it, and two synced skills were unpacked seconds after it was installed, which is the reported crash trigger. **Not confirmed fixed:** it bundles Bun 1.5.0 (`6a65ecb61`, not found in the public Bun repo), and `is_android_kernel()` still frees `x1` after the `faccessat` syscall, the pattern bun#50912 blames. 2.1.346 has the same code and is reported fine, so that alone does not predict a crash. Not tried on a fresh install.
- Before changing the pin, re-read both issues and the npm release list (`curl -s https://registry.npmjs.org/@anthropic-ai/claude-code`). Need a confirmed-working build, ideally tested on a device. If one exists, change `DEFAULT_VERSION` to `latest` and update the README section "Why the version is pinned" in the same change.

## Mechanism guarantee

The README states that the project uses no allocator/loader tricks, no binary edits, and only sets `DISABLE_AUTOUPDATER=1`. Keep that true, or update the README section "What this changes, and what it doesn't" in the same change. Any patch must declare its mechanism class, reversibility and system-library impact (CONTRIBUTING.md).

## How to test without a device

Stub `proot-distro`, `curl`, `apt-get` and `pkg` on PATH. Point `PREFIX` at a fake path containing `com.termux`, and `PD_BASE` at a fake proot-distro data dir (both overrides are supported). Stub both layouts: `containers/<n>/rootfs` (new, with `list -q`) and `installed-rootfs/<n>` (old, where `list -q` fails). Run scripts under `dash`. Do not run `install.sh` for real outside Termux, and never run `apt-get` or the Claude installer against the host while testing. Then:

```sh
find . -name '*.sh' -exec sh -n {} \; -exec dash -n {} \;   # no output = ok
find . -name '*.sh' -exec shellcheck -s sh {} +   # not yet run
```

Cases worth covering: fresh install, re-run (no Debian/Claude reinstall), `CLAUDE_VERSION=latest`, invalid version, non-Termux, non-aarch64, failed download, foreign launcher backup, doctor healthy/broken, uninstall yes/no.

## Unverified assumptions (confirm on a device, then update this file)

- Seen working on the maintainer's phone (their output, 2026-12-18, an existing setup: Debian 13 trixie, Claude 2.1.346 already installed): piped payload download, proot-distro/Debian detection (after a fix: the first version assumed `installed-rootfs/<name>`, but new proot-distro uses `containers/<name>/rootfs`; detection now uses `proot-distro list -q` plus both layouts), the `/mnt` bind, apt, skip-if-pinned-version-present, launcher backup and write; `doctor.sh` (piped from GitHub) passed all checks afterwards; the maintainer says the TUI starts through the generated launcher on 2.1.346 (their word, no log).
- Seen on a fresh Redmi Note 9 (maintainer's pasted output, 2026-12-19; Android/Termux versions not recorded): the piped `install.sh` installed proot-distro 5.3.0 (plus clang/llvm/python as its dependencies, about 621 MB) and a fresh Debian 13, then started apt inside Debian. The pasted install log is cut off mid-apt, so the official Claude installer step was not captured; afterwards the piped `doctor.sh` passed all checks (claude binary present, version matches pin 2.1.346, launcher present, auto-updater off). The maintainer says it worked end to end on this phone (their word, no TUI log).
- Seen as noise: `proot warning: can't sanitize binding "/proc/self/fd/0"` during install and in doctor's `claude --version` line when scripts are piped (probably stdin being a pipe; cause unconfirmed). `</dev/null` is now added to the `proot-distro login` calls in `install.sh` and `doctor.sh`; the maintainer first reported the warning still there on the Note 9, then (2026-12-19, their word, no log) that the stdin problem is now fixed. The maintainer says 0.1.1 fixed it in `doctor.sh` (their word, no log; `install.sh` not mentioned). The launcher is untouched (it needs a real stdin).
- Maintainer says (2026-12-20, their word, no log) Claude Code is smooth on a Redmi Note 15 5G, 8 GB RAM / 256 GB. `claude-termux device` (0.5.0) ran on a phone (maintainer's pasted output, 2026-12-20: model 25098RA98G, Android 16 / API 36, OS3.0, SM6475, 4 cores, 7367 MB RAM with 2338 MB available, 8191 MB swap, Termux 0.119.0-beta.3): all checks ok, verdict "looks good", `claude --version` in 876 ms, claude.ai 202 ms, api.anthropic.com 187 ms. It wrongly printed "proot-distro not installed" (`proot-distro --version` is not a working query); fixed after 0.5.1 by reading the version with `dpkg-query`, unverified on a device. Its RAM/storage/latency thresholds are still guesses to tune from more real output.
- NOT yet seen on a device: the official Claude installer's own output; long sessions; shellcheck. The default repo is `jordan15citizen/claude-termux` (override with `CLAUDE_TERMUX_REPO`).
- `uninstall.sh`: the maintainer says it works on their phone (2026-12-19, their word, no log; which Debian-removal answer, yes or no, and whether it ran standalone or via `claude-termux uninstall` were not stated).
- `claude-termux style` (0.2.0; Termux shell in 0.3.0): stub-tested only, never run on a device. Unseen: real apt/pkg installs of starship/eza/bat/zoxide, how it looks, and that Claude Code's own shell skips the aliases (it should, via `CLAUDECODE`).
- `claude-here`, `claude-termux` (and the `/sdcard` bind, `update` downloading from GitHub): stub-tested only, never run on a device. The old manual folder-binding recipe was also never verified.

## Commits

End commit messages with the attribution line the harness specifies. Keep the author as the repo-local git identity.
