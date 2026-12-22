# CLAUDE.md: instructions for Claude Code sessions in this repo

claude-termux is a small open-source installer for Claude Code on Android (Termux + proot-distro Debian). Read README.md and CONTRIBUTING.md first. This file is the short version of what matters, plus what is easy to get wrong.

## Layout

- `install.sh`: POSIX sh, runs in Termux. Preflight, installs proot-distro and Debian only if missing, binds `lib/distro-setup.sh` at `/mnt` and runs it in Debian, writes the launcher with printf, records the pin in `$PREFIX/etc/claude-termux.conf`.
- `lib/distro-setup.sh`: runs INSIDE Debian as root. apt packages, official Claude installer, then `patches.d/*.sh`.
- `patches/NN-name.sh`: contributed fixes (empty for now). See CONTRIBUTING.md.
- `lib/claude-here.in`, `lib/claude-termux.in`: templates `install.sh` fills with sed (`@PREFIX@` etc.) into `$PREFIX/bin`. All launchers carry the marker `claude-termux launcher`, which doctor/uninstall look for. `install.sh` also copies the scripts to `$PREFIX/share/claude-termux/`.
- `lib/markdown.awk`: renders `CHANGELOG.md` for `--changelog`. It knows only the Markdown used there.
- `lock-pin` and `unlock-pin` run the installer with `CLAUDE_TERMUX_KEEP_PIN=1`, which writes `KEEP_PIN=1` to the conf. The installer then keeps that version instead of `DEFAULT_VERSION` until another `CLAUDE_VERSION` is given.
- `$PREFIX/bin/claux` is a symlink to `claude-termux`; install and uninstall only touch it if it points there.
- `clean.sh`: `claude-termux clean`. Removes only what can be downloaded again. It asks for a separate "yes" per older Claude Code version (the maintainer wants it per version), because one of them may be the fallback for a crashing pin. Never touch `~/.claude`.
- `style.sh` (Termux side, also styles Termux's own bash/zsh via `pkg`) and `lib/style-distro.sh` (inside Debian), with assets `lib/style-shell.sh`, `lib/style-starship.toml`, `lib/style-colors-catppuccin-mocha.properties`: the opt-in `claude-termux style` feature. Config/package changes only, one marked block in Debian's `~/.bashrc`, reversible by `style undo`. The shell aliases must stay skipped when `CLAUDECODE` is set.
- `lib/menu.sh`: full-screen menu, drawn with escape codes and read with `stty`/`dd` (keys and taps), behind `claude-termux menu` and plain `claude-termux` on a tty. It only calls the launcher's own commands; keep it free of logic that belongs in them. After `update` the menu starts itself again, and after `uninstall` it exits, because they rewrite or remove the running files. Its mascot, Claux (a phone with a face, also in `--help`), is original on purpose: do not swap in Claude's own. The Santa hat shows only in December. A `✻` goes in front of the name in the menu and `--help`, and otherwise only in the changelog title and the progress line (`✻ Baking…`, one word per run, from `waiting` and `busy`) with its closing `✻ Baked for 12s [Action - Install]` or `✻ Burnt after …` and a message (`success`, `failure`; `die` calls `failure` when `ACTION` is set); groups keep their `●`.
- `lib/ui.sh`: output helpers. The look is the maintainer's own mock-up, so keep to it: a `●` per group with a blank line between groups, and under it one `Name — State` line per thing, the first one on `⎿`. `block` opens a group, `ok`/`warn`/`bad`/`info NAME STATE [HINT]` add a line (green, yellow, red, plain), `waiting` and `busy` show progress. It is sourced by `install.sh` once it has the payload, `style.sh`, the launcher and the two scripts that run in Debian (`install.sh` and `style.sh` copy it into the folder they bind at `/mnt`). `busy` hides output behind a spinner and gives the command no stdin: use it only for commands that never ask anything, so not for `pkg` or `proot-distro install`.
- CLI naming: commands are plain words with dashless short forms (`up`, `dv`); dashes are only for flags (`--help`, `--version`, `--changelog`). Keep it that way.
- `doctor.sh`, `device.sh`, `uninstall.sh`: install diagnostics, phone summary and removal. All are standalone (`doctor.sh` is also run through `curl | sh`), so a constant like the rootfs path and the few output helpers they need are duplicated on purpose. Keep their look in step with `lib/ui.sh`.

## Hard rules (from the maintainer)

1. **Ask before publishing.** Do not create a GitHub repo, push, open a PR, or publish anything without the user's explicit yes in this session. Local commits are fine only when asked.
2. **Only claim what was tested.** Label anything not run on a real Termux device as unverified, in docs and in your replies. Current status: partly seen on the maintainer's phones, the rest stub-tested only (see "Unverified assumptions" below); shellcheck has never run (binary download was blocked).
3. **No telemetry.** The only remote script we execute is `https://claude.ai/install.sh`, and the README explains that `curl | bash`. No other fetch-and-run.
4. **Few dependencies, all tiny.** Beyond what Termux ships: proot-distro. The menu used `dialog` (0.6) and `gum` (0.7 to 0.8); it now draws itself, and `uninstall.sh` still removes both. Ask before adding anything else.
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

Run `sh test.sh` (about 10 seconds here). It does the stubbing below and writes `logs/` (ignored by git): read `logs/error.log` first. When you change behaviour, add or adjust a check there. In the check functions use `fails cmd`, not `! cmd`, which `set -e` ignores. It does not cover the menu (needs a terminal) or the spinner. When the maintainer runs it in Termux from this checkout, the logs are readable here.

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
- Maintainer says (2026-12-20, their word, no log) Claude Code is smooth on a Redmi Note 15 5G, 8 GB RAM / 256 GB. `claude-termux device` (0.5.0) ran on a phone (maintainer's pasted output, 2026-12-20: model 25098RA98G, Android 16 / API 36, OS3.0, SM6475, 4 cores, 7367 MB RAM with 2338 MB available, 8191 MB swap, Termux 0.119.0-beta.3): all checks ok, verdict "looks good", `claude --version` in 876 ms, claude.ai 202 ms, api.anthropic.com 187 ms. It wrongly printed "proot-distro not installed" (`proot-distro --version` is not a working query); fixed after 0.5.1 by reading the version with `dpkg-query`, confirmed on the same phone on 2026-12-22 (shows 5.11.0). Its RAM/storage/latency thresholds are still guesses to tune from more real output.
- `lib/menu.sh` (the self-drawn version): run with Termux's own `dash`, `stty` and `dd` under a scripted terminal, with a stub launcher. The `lib/ui.sh` output was run the same way, with stub `pkg`, `apt-get`, `curl` and `proot-distro`; the spinner has not been seen over a real `apt-get` or the real Claude installer. On 2026-12-22 the maintainer said swiping "and stuff" works in the menu on their phone (their word, no details). Not reported on: the layout when the keyboard opens and closes, and `clean` with real downloads.
- `test.sh` ran in Termux on the maintainer's phone on 2026-12-22 (logs read from the checkout; same phone as above, screen 29x81): all 17 sandbox checks passed with no errors, and the real `doctor`, `device`, `--version` and `new-version` worked with the new output. The installed copy said 0.8.0: it was installed from the checkout before the 0.9.0 bump. shellcheck was skipped (not installed).
- `device.sh` with the 0.9.1 output ran from the checkout on the same phone (maintainer's pasted output, 2026-12-22): layout as intended, 8 cores, Claude Code starts in 617 ms, claude.ai 83 ms, api.anthropic.com 218 ms, verdict "Runs Smoothly". The maintainer is happy with the look. The other commands' 0.9.1 output has only been seen in the scripted terminal.
- 0.9.2 is installed on the maintainer's phone (read from its Termux files, 2026-12-22 12:12 UTC: same files as the release; `getprop` calls it REDMI Note 15 5G, 25098RA98G) and the maintainer says they ran it there. A Claude Code 2.1.355 session started with `DISABLE_AUTOUPDATER=1` had been up for over 4 hours. Claude Code usually runs on that phone itself, so check `/data/data/com.termux/files/usr/etc/claude-termux.conf` before writing "not tested on a device" in release notes.
- 0.10.0: a build from partway through its development (the `✻` title and the waiting line, still labelled 0.9.2) was installed on the maintainer's phone on 2026-12-22 at 13:51 UTC (read from its Termux files). The closing `✻ Baked for …` line and its messages are stub-tested only. No feedback on the look yet.
- NOT yet seen on a device: the official Claude installer's own output; shellcheck. The default repo is `jordan15citizen/claude-termux` (override with `CLAUDE_TERMUX_REPO`).
- `uninstall.sh`: the maintainer says it works on their phone (2026-12-19, their word, no log; which Debian-removal answer, yes or no, and whether it ran standalone or via `claude-termux uninstall` were not stated).
- `claude-termux style` (0.2.0; Termux shell in 0.3.0): the Termux part is in place on the maintainer's phone (packages from `pkg`, marked block in `.bashrc` and `.zshrc`, files dated 2026-12-19). The Debian part and the themes are stub-tested only. Unseen: the apt installs, how it looks, and that Claude Code's own shell skips the aliases (it should, via `CLAUDECODE`).
- `claude-here`, `claude-termux` (and the `/sdcard` bind, `update` downloading from GitHub): stub-tested only, never run on a device. The old manual folder-binding recipe was also never verified.

## Commits

End commit messages with the attribution line the harness specifies. Keep the author as the repo-local git identity.
