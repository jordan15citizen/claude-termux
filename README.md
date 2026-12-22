# claude-termux

One-command installer for [Claude Code](https://claude.com/claude-code) on Android, using Termux and proot-distro (Debian).

**Your phone has been a computer this whole time. Now it can have opinions about your code, too.**

- 📱 No root, no laptop, no cloud VM. One `curl | sh` and a Debian container does the rest.
- 📦 Reported on a fresh Redmi Note 9: about 105 MB to download and about 621 MB on disk (clang, llvm and python tag along as proot-distro dependencies). Your photo gallery has seen worse.
- 🐛 The bug behind the version pin has the most poetic error message ever shipped: `malloc: pointer is not the start of an allocated block`. Even the allocator is confused about where things begin.
- 📂 `cd` into any folder, type `claude-here`, and Claude works on *that* folder. No `--bind` incantations to memorise.
- ✅ Reported working on two real phones (the author's own reports, see [Tested on](#tested-on)). Not three. We are honest about it.

> **Status: partly verified, on two real phones (the author's own reports).** On one with an existing setup, `install.sh` completed, `doctor.sh` passed all checks and the TUI starts through the launcher. On the other, a fresh install worked, though its log is cut off partway. `uninstall.sh` is reported working without a log. See [Testing status](#testing-status) for exactly what has and has not been seen on a device.

## Install

In Termux (F-Droid or GitHub build, not the Play Store build):

```sh
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/install.sh | sh
```

> Prefer to read it first? Clone the repo and run `./install.sh`; a local checkout needs no extra download beyond Debian and Claude.

Then run `claude`. First run asks you to log in: open the printed URL in your phone's browser and paste the code back.

### Check that it works (doctor)

Something wrong, or just want to confirm the install? If it is already installed, run `claude-termux doctor`. Otherwise run the diagnostics in Termux. It prints the exact fix for each failed check:

```sh
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/doctor.sh | sh
```

To keep a log you can share when reporting a problem:

```sh
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/install.sh | sh 2>&1 | tee ~/install.log
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/main/doctor.sh | sh 2>&1 | tee ~/doctor.log
```

To install a fixed release instead of `main` (for example `v0.1.0`):

```sh
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/v0.1.0/install.sh | CLAUDE_TERMUX_REF=v0.1.0 sh
```

fish/zsh users: paste the line above as-is (it contains no heredocs). If you ever paste multi-line snippets, run `bash` first.

## What it does

1. Checks you are in Termux on `aarch64`; stops with a clear message otherwise.
2. Installs `proot-distro` if missing and Debian if missing. Existing installs are kept.
3. Runs `lib/distro-setup.sh` inside Debian (bound at `/mnt`): installs `curl ca-certificates git ripgrep`, then Claude Code with the official installer. Then it runs any scripts in `patches/`.
4. Writes `$PREFIX/bin/claude`, a launcher that runs `proot-distro login debian --shared-tmp -- env DISABLE_AUTOUPDATER=1 /root/.local/bin/claude "$@"` (the env var is only set when pinned).
5. Writes `$PREFIX/bin/claude-here`, the same launcher plus `--bind "$PWD:/work"` (and shared storage at `/sdcard` if `termux-setup-storage` was run), starting in `/work`, and `$PREFIX/bin/claude-termux` to manage the install (see below). A file of either name that is not ours is left alone. A copy of the scripts is kept in `$PREFIX/share/claude-termux/`.
6. Records the pin in `$PREFIX/etc/claude-termux.conf` so `doctor.sh` can compare.

It is safe to re-run. It does not collect telemetry, and it never asks for or prints credentials.

### The `claude-termux` command

Once installed, you do not need the one-liners or a checkout any more:

```sh
claude-termux              # menu: pick a task by tapping, number or arrow keys (same as `claude-termux menu`, short `m`)
claude-termux --help       # commands
claude-termux --changelog  # what changed in each release (scrollable)
claude-termux --version    # claude-termux version and the Claude Code setting
claude-termux doctor       # short: d. diagnose, prints the exact fix per failure
claude-termux device       # short: dv. phone summary (Android, chip, RAM, storage, network) and a smoothness check, read-only
claude-termux fix          # short: f. run doctor, re-run the installer if it finds a problem, check again
claude-termux clean        # short: c. free space: package downloads, leftover files, older Claude Code versions (asks for each one)
claude-termux new-version  # short: nv. newest Claude Code on npm vs your pin (read-only)
claude-termux lock-pin     # short: lp. stay on the Claude Code you have, or `lock-pin 2.1.346` for that version
claude-termux unlock-pin   # short: ulp. install the newest Claude Code and let it update itself
claude-termux style        # short: st. prettier terminal (prompt, tools, theme; see below), `style undo` reverses it
claude-termux update       # short: up. install the newest claude-termux from GitHub; skipped if you already have it
claude-termux install      # short: i. re-run the stored installer (CLAUDE_VERSION=latest, CLAUDE_FORCE=1 work)
claude-termux uninstall    # short: un. removes the launchers; removes Debian only after you type yes
claude-termux here         # short: he. same as claude-here
```

`claux` is a link to `claude-termux`, so `claux` opens the menu and `claux c` cleans up.

`claude-here -h/--help/-v/--version` (alone) shows the `claude-termux` help/version; use `claude --help` for Claude Code's own. `update` downloads `install.sh` from this repo's GitHub (`main`, or `CLAUDE_TERMUX_REF=<tag>`) to a temp file and runs it, the same thing as the install one-liner. The scripts `./doctor.sh` and `./uninstall.sh` in a checkout do the same as `doctor` and `uninstall`.

### Make the terminal stylish (optional)

Nothing below happens during a normal install. Run it when you want it:

```sh
claude-termux style          # everything: Debian prompt and tools, Termux shell, theme
claude-termux style prompt   # starship prompt in Debian
claude-termux style tools    # eza, bat, zoxide in Debian
claude-termux style termux   # the same prompt and tools in Termux's own shell (bash and zsh)
claude-termux style theme    # Catppuccin Mocha colours for Termux
claude-termux style all amoled   # same as all, with the true-black theme (also: style theme amoled)
claude-termux style undo     # take it all back
```

- **Prompt:** [starship](https://starship.rs) with a Catppuccin Mocha palette. It shows the folder, the git branch and status, slow-command timing, and a `[claude-here]` badge when you are in a `claude-here` folder. It uses no icons, so no special font is needed.
- **Tools:** `eza` behind `ls`, `ll`, `la` and `tree`; `bat` behind `cat`; `zoxide` gives you `z <folder>`. They come from Debian's own `apt`, and a package that is missing from your Debian release is skipped with a warning. Open a new Debian shell (`proot-distro login debian`) to see them.
- **Termux itself:** `style termux` installs `starship eza bat zoxide` with `pkg` and gives Termux's own shell the same prompt and aliases. It adds the same marked block to `~/.bashrc`, and to `~/.zshrc` if you use zsh. Open a new Termux session to see it.
- **Theme:** `catppuccin-mocha` (default) or `amoled`: true `#000000` background, so AMOLED pixels switch off, with the same text and accent colours. The prompt and `bat` set no backgrounds, so they follow either theme. Writes `~/.termux/colors.properties` and runs `termux-reload-settings`. An existing file is moved to `colors.properties.claude-termux.bak` and put back by `style undo`.
- **Claude Code is not affected:** the aliases load only in interactive shells and are skipped when `CLAUDECODE` is set, so the shell commands Claude runs see plain `ls` and `cat`. (Unverified on a device, see below.)
- Run `style undo` *before* `claude-termux uninstall`, because uninstall removes the scripts. Uninstall still puts your old Termux colours back, but it leaves the style blocks in `~/.bashrc`/`~/.zshrc` (Termux) and in Debian alone. They are harmless: they only load files that stay in `~/.config/claude-termux/`. The packages stay after `style undo`; remove them with `pkg uninstall` (Termux) or `apt-get remove` (Debian) if you want.

## What this changes, and what it doesn't

**Mechanism.** The pin is a version choice, not a patch. The scripts install an older official Claude Code release and run it through a shell wrapper with one environment variable. They contain no allocator or loader tricks and no binary edits:

- no `LD_PRELOAD`, `LD_LIBRARY_PATH`, allocator/`MALLOC_*` variables, or custom loader;
- no editing of the Claude Code binary (no `patchelf`, `sed -i` on binaries, or byte patching);
- the only variable the launchers set is `DISABLE_AUTOUPDATER=1`, and only when pinned. `claude-here` also passes proot-distro's own `--bind` option, which maps folders into the container and changes no binaries or libraries. The `ANDROID_ROOT` idea in the troubleshooting table is something you can run by hand. The scripts never apply it.

(Checked by grepping the scripts for these primitives and by reading them. The shipped `patches/` directory is empty.)

**Where it writes.**

| Where | What | Removed by `uninstall.sh`? |
| --- | --- | --- |
| Termux `$PREFIX/bin/claude` | the launcher script (an existing file is moved to `claude.bak` and restored on uninstall) | yes |
| Termux `$PREFIX/bin/claude-here`, `$PREFIX/bin/claude-termux`, `$PREFIX/bin/claux` | the folder-binding launcher, the management command and a short link to it (an existing `claux` that is not ours is left alone) | yes |
| Termux `$PREFIX/share/claude-termux/` | a copy of the scripts and the changelog | yes |
| Termux `$PREFIX/etc/claude-termux.conf` | the recorded pin | yes |
| Termux packages | `proot-distro` and its dependencies, via `pkg install` | only if you type `yes` after Debian is removed. `gum` and `dialog`, used by the menu of older versions, are removed if present |
| `$PREFIX/var/lib/proot-distro/.../debian` | the Debian rootfs | only if you type `yes` |
| Inside Debian: packages | `curl ca-certificates git ripgrep` plus their dependencies, via `apt-get install` | with the rootfs |
| Only after `claude-termux style`: Termux `~/.termux/colors.properties` | Catppuccin Mocha colours (an existing file is backed up) | yes, and the backup is restored |
| Only after `claude-termux style termux`: Termux `~/.bashrc`, `~/.zshrc`, `~/.config/claude-termux/` | one marked block per rc file, plus the shell and starship files; packages `starship eza bat zoxide` via `pkg install` | `claude-termux style undo` (packages stay) |
| Only after `claude-termux style`: inside Debian | `starship eza bat zoxide` via `apt-get`; `~/.config/claude-termux/`; one marked block in `/root/.bashrc` | `claude-termux style undo` (packages stay), or with the rootfs |
| Inside Debian: `/root/.local/bin/claude`, `~/.claude` | Claude Code and its login/config, written by the official installer | with the rootfs |

**System libraries.** Nothing here modifies Android, Termux's own libraries, or existing Debian libraries. Everything runs in userspace under PRoot, with no root on the phone. `apt-get install` adds packages and their dependencies to the Debian container the normal way. It does not replace or patch libraries that are already there, and `apt-get update` only refreshes package lists.

**Reversible?** Yes, with two caveats. To undo everything, run `./uninstall.sh`, answer `yes` to remove Debian, then `yes` again if you want the `proot-distro` package gone too. If you answer no, the launcher is removed but the Debian container, its packages, Claude Code and your login stay. To go back to an unpinned install, re-run `CLAUDE_VERSION=latest ./install.sh`; no cleanup is needed first.

**Contributed patches are different.** A script in `patches/` runs as root inside the container and can do anything, so the guarantees above cover only what ships in this repo. [CONTRIBUTING.md](CONTRIBUTING.md) requires every patch to say which kind of mechanism it is (wrapper/env, or binary/loader/library edit) and whether it can be undone. Review those before merging.

## About the `curl | bash`

Two things are fetched from the network and executed:

1. **This repo's `install.sh`**, if you use the one-liner. You can read it first, or clone the repo and run it locally. When piped, it downloads this repo's tarball from GitHub to get `lib/` and `patches/`.
2. **`https://claude.ai/install.sh`**, Anthropic's official installer, run *inside* the Debian container as root there. This is the only third-party script executed. The script downloads it to a temp file first (so a failed download is not piped into bash), then runs it. Nothing else is fetched and run.

## Why the version is pinned

Some Claude Code builds crash on arm64 under PRoot with `panic: malloc: pointer is not the start of an allocated block`. It started with 2.1.347, the first to bundle Bun 1.5.0. `claude --version` still works on those builds, so the crash only shows up in a session. The pin keeps you on a build that has been seen working, and sets `DISABLE_AUTOUPDATER=1` so it does not upgrade itself.

- Bun report: [oven-sh/bun#50912](https://github.com/oven-sh/bun/issues/50912), closed 2026-12-16. It says the fix is PR #50809 (commit `07641907c47`).
- Claude Code report: [anthropics/claude-code#117449](https://github.com/anthropics/claude-code/issues/117449), open.
- **Crashing:** 2.1.347, 2.1.348 and 2.1.352 (reports in #117449), and 2.1.353 (the author's phone, no log).
- **Default pin since 0.8.0: 2.1.355** (npm's `latest` on 2026-12-22). It works on the author's phone, on an existing setup, after a short time in use. **It is not confirmed to contain the fix:** it still bundles Bun 1.5.0 (`6a65ecb61`), and the code blamed for the crash looks unchanged in the binary. It has not been tried on a fresh install.
- **If it crashes for you,** go back to 2.1.346 (Bun 1.4.6), the pin before 0.8.0: `claude-termux lock-pin 2.1.346`. That choice survives `claude-termux update`.

Apart from the 2.1.353 and 2.1.355 results, these are third-party reports, not something I reproduced. If a newer release works for you, send a PR updating the table below.

## Unpin / choose a version

```sh
claude-termux lock-pin             # stay on the version you have
claude-termux lock-pin 2.1.346     # switch to this version and stay on it
claude-termux unlock-pin           # newest version, updates itself
```

These choices survive `claude-termux update`. Without one, `update` moves you to the default pin of the new release. From a checkout, or for a one-time choice that the next `update` may replace:

```sh
CLAUDE_VERSION=latest ./install.sh      # newest, auto-updater left at default
CLAUDE_VERSION=stable ./install.sh      # Anthropic's stable channel
CLAUDE_VERSION=2.1.355 ./install.sh     # explicit pin (this is the default)
CLAUDE_VERSION=2.1.346 ./install.sh     # the older pin, if 2.1.355 crashes
CLAUDE_FORCE=1 ./install.sh             # reinstall even if the version matches
```

Before unpinning, check the two issues above. When a fixed build is confirmed, change `DEFAULT_VERSION` in `install.sh` to `latest`.

## Binding project folders

Claude only sees the Debian filesystem, so by default it cannot see your Termux files. The installer adds a second command for that:

```sh
cd ~/projects/myapp
claude-here
```

`claude-here` binds the current folder at `/work` inside Debian and starts Claude there. If you ran `termux-setup-storage` once, your shared storage (Downloads, DCIM, Documents and so on) is also bound at `/sdcard`, so Claude can read and write it. Arguments pass through (`claude-here --resume`).

Run plain `claude` for the old behaviour (Debian only). `claude-here` is regenerated by `install.sh` like `claude`, so do not edit it. Want a different mapping? Copy it to your own script and change the `--bind` flags.

**Heads-up:** bound folders are live. Claude can edit or delete files there, so run it in a git repo or a copy when it matters. **Unverified:** `claude-here` has only been tested against a stub `proot-distro`, not on a device. Whether the `/sdcard` bind works on every Android version is unknown.

## Tested on

| Device | Android / ROM | Termux | Claude Code | Result |
| --- | --- | --- | --- | --- |
| Redmi Note 15 5G (8 GB RAM / 256 GB) | HyperOS | _version?_ | 2.1.346 | `install.sh` (piped one-liner) completed on a phone that already had proot-distro, Debian 13 (trixie) and Claude Code 2.1.346 from the manual steps (author's output, 2026-12-18). `doctor.sh` (piped from GitHub) then passed all checks on the same phone, and the author reports the Claude Code TUI starts through the generated launcher (2.1.346, no Bun panic). Author reports (2026-12-20, their word, no log) that Claude Code runs smoothly on this phone (8 GB RAM / 256 GB storage). `claude-termux device` was run on a phone (author's pasted output, 2026-12-20: Android 16, 7367 MB RAM, all checks ok); it misreported proot-distro as not installed, fixed after 0.5.1 and not yet re-run. Not yet run on this phone: a fresh install; long sessions untested. |
| Redmi Note 9 | _Android version?_ | _version?_ | 2.1.346 | Fresh Termux: `install.sh` (piped one-liner) installed proot-distro and a fresh Debian 13, then the Claude step; `doctor.sh` passed all checks (author's output, 2026-12-19). The author reports it worked; the install log was cut off, so the official Claude installer's output was not captured. Long sessions untested. |
| The author's phone (model not recorded) | _Android version?_ | _version?_ | 2.1.355 | Updated with `claude update` on an existing setup (2026-12-22). A session ran without the Bun panic, and the author reports it works. Short use only; not installed through these scripts. |
| _add yours_ | | | | |

When adding a row, say whether you used the scripts or manual steps.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `panic: malloc: pointer is not the start of an allocated block` when `claude` starts the UI, while `--version` works | Some builds from 2.1.347 on bundle a Bun 1.5.0 that breaks under PRoot on arm64 | `CLAUDE_VERSION=2.1.346 CLAUDE_FORCE=1 ./install.sh`. A user in #117449 reports `env -u ANDROID_ROOT claude` avoids it on 2.1.352 (single report, not tested here). |
| Claude upgrades itself and then crashes | auto-updater ran | Re-run `./install.sh` (it sets `DISABLE_AUTOUPDATER=1` when pinned) |
| `~/.local/bin is not in your PATH` during install | Installer warning | Harmless; the launcher uses the absolute path |
| `claude: command not found` in Termux | Launcher missing or `$PREFIX/bin` not on PATH | `./doctor.sh`, then `./install.sh` |
| `Error: container 'debian' already exists` / `could not install debian` | Older versions of these scripts looked for the Debian rootfs at the pre-5.x `installed-rootfs/` path, so newer proot-distro (which stores it under `containers/<name>/rootfs`) looked "missing" | Re-run the install one-liner to get the fixed scripts. They now ask `proot-distro list -q` first. Reported on a real device. |
| Pasted heredoc fails in fish/zsh | Those shells do not support it | Run `bash` first, or use the one-liner |
| Claude cannot see your files | It only sees the Debian filesystem | `cd` into the folder and run `claude-here`; see [Binding project folders](#binding-project-folders) |
| Session killed when screen is off | Android/HyperOS battery management | `termux-wake-lock`; set Termux battery to "No restrictions"; lock it in Recents |
| `error: this must run inside Termux` | `$PREFIX` does not contain `com.termux` | Run it inside the Termux app |
| `unsupported architecture` | Not aarch64 | Only aarch64 phones are supported |

## Testing status

- Verified here: `sh -n` and `dash -n` on all scripts; install, re-run, `latest`, invalid version, non-Termux, non-aarch64, failed installer download, foreign-launcher backup, patch hooks, doctor (healthy and several broken states) and uninstall (confirm/decline), all against stub `proot-distro`/`curl`/`apt-get` on an aarch64 Linux host.
- **Fresh install on a Redmi Note 9** (author's pasted output, 2026-12-19; Android and Termux versions not recorded; the author reports it worked end to end, with no TUI log): the piped `install.sh` installed proot-distro and a fresh Debian 13 and started the apt step. The pasted log is cut off partway, so the official Claude installer's output was not captured. Afterwards the piped `doctor.sh` passed all checks (claude binary present, version 2.1.346 matches the pin, launcher present, auto-updater off). The install pulls about 105 MB of Termux packages (about 621 MB on disk, including clang, llvm and python as proot-distro dependencies) plus the Debian image. A harmless `proot warning: can't sanitize binding "/proc/self/fd/0"` line appeared when piped; cause not confirmed.
- **Seen on a real device** (author's output, re-run on an existing setup): the piped install downloads and unpacks the payload; it detects an existing `proot-distro` and Debian; the `/mnt` bind and the in-distro script run; `apt-get` runs; it skips the Claude install when the pinned version is already there; it backs up an existing `claude` launcher and writes ours; `doctor.sh` reports all checks passing afterwards; the author reports the TUI starts through the launcher on the pinned 2.1.346 (reported by the author, not captured here). The first public version failed here because it looked for Debian in the old `installed-rootfs/` path, while newer proot-distro uses `containers/<name>/rootfs`. That is fixed by asking `proot-distro list -q`, with directory fallbacks.
- **Reported working, no log:** `uninstall.sh` (the author's word, 2026-12-19; details not recorded).
- **`claude-termux style` (0.2.0, Termux shell added in 0.3.0): stub-tested only, never run on a device.** Checked against stub `proot-distro` and a fake Termux and Debian home (bash and zsh): apply, re-apply (one block, no duplicate lines), partial parts, undo, backup and restore of colours, `uninstall.sh` restoring colours, the `CLAUDECODE` guard, and the starship config parses as TOML. Not seen: the real `apt` and `pkg` installs of `starship eza bat zoxide`, how the prompt looks, and whether Claude Code's own shell really skips the aliases.
- **Not yet seen on a device:** the official Claude installer's own output (skipped on one phone, cut off in the other's log); `claude-here`; long sessions.
- **Not yet run at all:** shellcheck.

## Contributing patches

See [CONTRIBUTING.md](CONTRIBUTING.md). Short version: one fix per PR, with symptom, cause, source link and how to test.

## License

[MIT](LICENSE). This covers the scripts in this repo, not Claude Code itself.
