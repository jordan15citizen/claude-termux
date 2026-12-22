# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/). Versions follow [SemVer](https://semver.org/) for the installer itself; the Claude Code version it installs is a separate pin (see README, "Why the version is pinned").

## [Unreleased]

## [0.11.0] - 2026-12-22

### Changed
- claude-termux is now written in Python, with only the standard library. Current proot-distro is written in Python too, so this adds no package; if Python is missing, `install.sh` installs it together with proot-distro. The commands, the menu and the output stay the same. `install.sh` and `doctor.sh` are still `sh` and run with the same one-liners, and so are the `claude` and `claude-here` launchers. Installing it over 0.10.0 worked on a Redmi Note 15 5G; the other commands are tested with a fake Termux and Debian only.
- `device.sh`, `clean.sh`, `style.sh` and `uninstall.sh` are gone from the checkout. Use `claude-termux <command>`, or `python3 claude_termux <command>` in a checkout.
- `test.sh` is now `test.py`. It also tests the menu, `device`, `fix`, a full uninstall, a failed download and commands that are not ours, runs its groups at the same time, and ends with the time it took. shellcheck ran for the first time and found nothing.

### Fixed
- `device` could show too few cores, because Android sometimes gives Termux only some of them.
- Lines with `—`, `✻` or other special characters were wrapped too early.

## [0.10.0] - 2026-12-22

### Added
- `install`, `update`, `lock-pin`, `unlock-pin`, `doctor`, `device`, `clean` and `style` end with the time they took and what they did, such as `✻ Baked for 12s [Action - Install]`, and a short message below it. If they fail, the line is red and says `✻ Burnt after 12s [Action - Install]`. `clean` does not count the time it waits for your answers.
- While a command waits for something, it shows a line such as `✻ Baking…` below the current step. The word is picked from a list of 30, and the installer's old `Working…` line uses it too.

### Changed
- A `✻` stands in front of the name in `--help` and in the menu at every screen width, as it already did on small screens.
- The closing verdicts such as "All Checks Passed" and "Runs Smoothly" are gone. `doctor` now counts the problems, and `clean` shows the space it freed, in the closing message.

### Fixed
- Two waiting messages in a row no longer run together on one line, and Ctrl-C clears the one on screen.

## [0.9.2] - 2026-12-22

### Added
- A mascot, Claux: a small phone with a face, in the menu and `--help`. In the menu it smiles when Claude Code is installed and matches your version choice, looks surprised when the version differs, and has crossed-out eyes when Claude Code is missing. In December it wears a Santa hat.

## [0.9.1] - 2026-12-22

### Added
- `test.sh`: tests the commands in a temporary folder with fake downloads and, in Termux, checks the real install read-only. Writes `logs/test.log`, `logs/error.log` and `logs/device.log`.

### Changed
- `claude-termux --help` is grouped like the menu, in aligned columns that fit a phone screen. An unknown command prints one line that points to it instead of the whole help.
- Output looks like Claude Code's own: a `●` per group and one `Name — State` line for each thing under it. While something runs, its latest output and a `✶ Working…` line with the time are shown.

## [0.9.0] - 2026-12-22

### Added
- MIT license (`LICENSE`).
- `claude-termux clean` (short `c`, and "Free up space" in the menu): clears downloaded packages in Termux and Debian and files left by interrupted commands, and asks about each older Claude Code version, removing it only if you type `yes` for that one. Stub-tested only.
- `claude-termux lock-pin [X.Y.Z]` (short `lp`): stay on the Claude Code version you have, or on the one you name. `claude-termux unlock-pin` (short `ulp`): install the newest one and let it update itself. Unlike `CLAUDE_VERSION=... claude-termux install`, the choice survives `claude-termux update`. The menu has both under "Claude Code version".
- `claude-termux --changelog` renders the Markdown (headings, bullets, code, wrapped to the screen). Piped, it still prints the plain file.
- `claux`, a short link to `claude-termux`. An existing file of that name is left alone, and `uninstall` removes only our link.
- The menu works by tapping an item, swiping, pressing its number, or arrow keys and Enter. It shows the installed Claude Code version, the current folder and memory use, a description of the selected item, and which colour theme is in use. It adapts to the screen size, including when the keyboard opens. Uninstall asks before it starts.

### Changed
- Commands print in the same style as the menu: ✓ done, › working, ! worth knowing, ✗ failed with a → fix below it, wrapped to the screen width. Installing packages and Claude Code inside Debian shows a spinner with the time and the latest line of output, and the end of the log if it fails. `pkg` and `proot-distro install` still show their own output, because they can ask questions. Piped output has no colours or spinner.
- `claude-termux update` stops early when you already have the newest version (setting `CLAUDE_VERSION`, `CLAUDE_FORCE` or `CLAUDE_TERMUX_REF` still runs it). With `latest` or `stable`, the installer asks npm first and skips the Claude Code download when you already have that version.
- After an update the menu reopens instead of closing.
- The first-run tips are only shown on the first install, not after every update.
- Ctrl-C during an install stops it and removes its temporary files.
- The menu draws itself in plain `sh` instead of calling `gum`. `install.sh` no longer installs `gum` and `doctor` no longer checks for it; `uninstall.sh` still removes it from older installs. Tested with Termux's own `dash`, `stty` and `dd` in a scripted terminal, not yet by hand in the Termux app.

## [0.8.0] - 2026-12-22

### Changed
- Default Claude Code pin: 2.1.346 -> 2.1.355. The maintainer reports it works on their phone (existing setup, short use). It is not confirmed to contain the fix for the Bun 1.5.0 panic under PRoot, and it has not been tried on a fresh install. If it crashes, go back with `CLAUDE_VERSION=2.1.346 claude-termux install`.
- `claude-termux update` moves existing installs to the new pin. Set `CLAUDE_VERSION=2.1.346` in front of it to stay on the old one.
- Docs: removed statements that contradicted later device reports (fresh install, `uninstall.sh`, 2.1.353), and the documented syntax check now covers every script, including `device.sh` and `style.sh`. `device.sh` and `style.sh` are now executable, like the other scripts.

## [0.7.0] - 2026-12-20

### Changed
- The menu uses `gum` instead of `dialog`, which looked bad on a phone. `install.sh` installs `gum` with `pkg` (the maintainer approved it as small enough for a Redmi Note 9), `doctor` warns if it is missing, and `uninstall.sh` removes it. `uninstall.sh` also removes a leftover `dialog` from 0.6.x installs; the old `dialog` stays installed until then. Pick with the arrow keys and Enter; there is a Quit entry for phones without an Esc key. Stub-tested only; `gum` itself was not run, not on this host and not on a device.

## [0.6.5] - 2026-12-20

### Added
- `claude-termux --changelog`: shows the changelog (in `less` when there is one and you are on a terminal, else plain). `install.sh` now copies `CHANGELOG.md` next to the other installed files. Also a "What's new" entry in the menu. Stub-tested only; not run on a device.

### Changed
- Dashes are for flags only. Commands are plain words, and the short forms lost their dash: `m`, `he`, `d`, `dv`, `f`, `nv`, `st`, `up`, `i`, `un`. The old dashed forms (`-up`, `-dv`, ...) no longer work; `-h`, `--help`, `-v` and `--version` are unchanged. Run `claude-termux update` (or `up`) to get this; the installed command is replaced by the installer.
- `--help` lists commands and flags separately.

## [0.6.0] - 2026-12-20

### Added
- `claude-termux menu` (`-m`, and plain `claude-termux` on a terminal): pick a task from a `dialog` menu (arrow keys, or tap the number) instead of remembering commands: start Claude Code here, check install, check phone, fix, prettier terminal (submenu), newer Claude Code, update, uninstall. `install.sh` now installs the small `dialog` package with `pkg` (new dependency, approved by the maintainer) and `doctor` warns if it is missing. `uninstall.sh` removes `dialog`, and asks (type `yes`) before removing the `proot-distro` package once Debian is gone or was never there; it keeps proot-distro while Debian stays. Plain POSIX sh in `lib/menu.sh`; every entry just runs the matching `claude-termux` command. Piped or non-terminal use still prints the help. Stub-tested only; not run on a device.

## [0.5.2] - 2026-12-20

### Fixed
- `claude-termux device` reported "proot-distro not installed" on a phone where it is installed: `proot-distro --version` is not a working query. It now reads the version with `dpkg-query` and falls back to "installed". Stub-tested only; not re-run on a device.

### Changed
- `device`: the closing line no longer says it has never run on a real device (first real run: 2026-12-20, author's pasted output, all checks ok).

## [0.5.1] - 2026-12-20

### Fixed
- `claude-termux update` printed `Syntax error: Unterminated quoted string` after a successful install: the installer rewrites the launcher while the old copy is still running, and sh read on from the old offset in the new file. `update` now exits right after the installer returns. The error only appears when updating from a version older than 0.5.1, once; the install itself completed. Stub-tested only; not run on a device.

## [0.5.0] - 2026-12-20

### Added
- `claude-termux device` (`-dv`, also `./device.sh`): read-only phone summary (model, Android/ROM, chip, cores, RAM, free storage, Termux and proot-distro versions) plus checks for low RAM/storage/cores, Android's background-process killer, aggressive OEMs, `claude --version` start time inside Debian, and latency to claude.ai and api.anthropic.com (`CLAUDE_TERMUX_NET_TEST=0` skips the network part). Ends with a verdict. The thresholds are rules of thumb. Stub-tested only; not run on a device. `install.sh` now copies `device.sh` into the installed share directory.

### Changed
- Removed section banners and numbered step comments from `install.sh`, `doctor.sh` and `device.sh`. No behaviour change.

Not run on a device: shellcheck has still never run.

## [0.4.1] - 2026-12-19

### Changed
- The installer's Debian step and `claude-termux style` (Debian and Termux sides) check for their packages with `dpkg -s` and skip apt/pkg entirely when all are present. When some are missing, only those are installed. Nothing ever ran upgrade. Debian style path stub-tested; the other paths syntax-checked only; none run on a device.
- `style theme` now prints the background value it wrote and where the files came from, and says to reopen Termux if `termux-reload-settings` is missing. The black-background problem reported on a phone is not diagnosed yet (possibly a stale installed copy or an override); unverified on a device.

## [0.4.0] - 2026-12-19

### Added
- `amoled` theme: `claude-termux style theme amoled` or `claude-termux style all amoled`. True black background, Catppuccin Mocha text and accents. Switching themes keeps your original colours as the one backup. `uninstall.sh` restores them for either theme. Stub-tested only; not run on a device.

## [0.3.0] - 2026-12-19

### Added
- `claude-termux style termux`: the same starship prompt and `eza`/`bat`/`zoxide` aliases in Termux's own shell, via `pkg`. One marked block in `~/.bashrc`, and in `~/.zshrc` if you use zsh; files in `~/.config/claude-termux/`. `style` (all) now includes it; `style undo` removes it. `lib/style-shell.sh` now detects bash or zsh. Stub-tested only (bash and zsh); not run on a device.

### Changed
- README: "Make the terminal stylish" and the write-table cover the Termux shell.

## [0.2.0] - 2026-12-19

### Added
- `claude-termux style [all|prompt|tools|theme|undo]` (`-st`): optional, nothing runs at install. Starship prompt (Catppuccin Mocha, no Nerd Font needed, `[claude-here]` badge), `eza`/`bat`/`zoxide` behind `ls`/`ll`/`la`/`tree`, `cat` and `z`, and Termux colours (`~/.termux/colors.properties`, existing file backed up). Debian side is one marked block in `~/.bashrc` plus `~/.config/claude-termux/`; aliases are skipped in non-interactive shells and when `CLAUDECODE` is set. `uninstall.sh` restores the old Termux colours. Stub-tested only; not run on a device.
- README: "Make the terminal stylish" section; the write-table and testing status list the new files.

## [0.1.2] - 2026-12-19

### Added
- `claude-termux` short flags: `-he` (here), `-d` (doctor), `-up` (update), `-i` (install), `-un` (uninstall). Stub-tested only; not run on a device.
- `claude-here` launcher, written by `install.sh`: binds the current folder at `/work` (and shared storage at `/sdcard` when `~/storage/shared` exists), starts Claude in `/work`. `uninstall.sh` removes it. Stub-tested only; not run on a device.
- `claude-termux` command (`-h/--help`, `-v/--version`, `doctor`, `update`, `install`, `uninstall`, `here`), written by `install.sh` from `lib/claude-termux.in`. The scripts are kept in `$PREFIX/share/claude-termux/` so it works offline; `update` downloads `install.sh` from GitHub first. `claude-here` answers a lone `-h/--help/-v/--version` with the `claude-termux` help/version. `doctor.sh` warns if either command is missing. `uninstall.sh` removes both and the stored copy. Stub-tested only (help, version, here, doctor, failed update, install, uninstall); not run on a device.
- README: hook with facts and jokes; rewrote "Binding project folders" around `claude-here`.

### Changed
- Docs: the maintainer now reports the proot `/proc/self/fd/0` warning is fixed in `doctor.sh` as of 0.1.1 (their word, no log; `install.sh` not mentioned). Supersedes the 0.1.1 note that it was still there.
- Docs: the maintainer reports `uninstall.sh` works on their phone (their word, no log; details not recorded).

## [0.1.1] - 2026-12-19

### Fixed
- `install.sh` and `doctor.sh` give `proot-distro login` `</dev/null` as stdin, intended to stop `proot warning: can't sanitize binding "/proc/self/fd/0"` on piped runs. **Did not fix it on the Redmi Note 9: the author reports the warning is still there** (cause unconfirmed; a cached copy of the script is possible but unchecked). Harmless, so the change is left in.
- `doctor.sh` shows the version line from `claude --version` even if proot-distro prints warnings first, so the warning no longer hides the version. Stub-tested only.

### Added
- Coloured output in `install.sh` and `doctor.sh` on a terminal. Off when output is piped or redirected, or when `NO_COLOR` is set. Stub/pty-tested only; not seen on a device.

### Changed
- README: added doctor, log-capture and tagged-install commands (unverified on a device beyond the doctor one-liner).
- Docs: recorded a fresh Termux install on a Redmi Note 9 (install worked and `doctor.sh` passed, per the author; Claude installer output not captured). Noted the harmless proot `/proc/self/fd/0` warning and the install size.

## [0.1.0] - 2026-12-19

First tagged version. Status: **unverified beyond a partial on-device run**. On the maintainer's phone (existing Debian 13 setup, Claude Code 2.1.346) the piped download, Debian detection, `/mnt` bind, apt, launcher write, `doctor.sh` and TUI start were seen working. Not yet seen on a device: fresh Debian install, the official Claude installer step, `uninstall.sh`, long sessions. shellcheck has never run.

### Added
- `install.sh`, `doctor.sh`, `uninstall.sh`, `lib/distro-setup.sh`, empty `patches/`.
- `VERSION` file and `CLAUDE_TERMUX_VERSION` in `install.sh`; the version is recorded in `$PREFIX/etc/claude-termux.conf`.
- Claude Code pinned to 2.1.346 (Bun 1.5.0 panic on arm64 under PRoot in 2.1.347+).
