# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/). Versions follow [SemVer](https://semver.org/) for the installer itself; the Claude Code version it installs is a separate pin (see README, "Why the version is pinned").

## [Unreleased]

### Fixed
- `install.sh` and `doctor.sh` give `proot-distro login` `</dev/null` as stdin, so a piped run should no longer print `proot warning: can't sanitize binding "/proc/self/fd/0"` or show it in doctor's version line. Stub-tested only; unverified on a device.

### Changed
- README: added doctor, log-capture and tagged-install commands (unverified on a device beyond the doctor one-liner).
- Docs: recorded a fresh Termux install on a Redmi Note 9 (install worked and `doctor.sh` passed, per the author; Claude installer output not captured). Noted the harmless proot `/proc/self/fd/0` warning and the install size.

## [0.1.0] - 2026-12-19

First tagged version. Status: **unverified beyond a partial on-device run**. On the maintainer's phone (existing Debian 13 setup, Claude Code 2.1.346) the piped download, Debian detection, `/mnt` bind, apt, launcher write, `doctor.sh` and TUI start were seen working. Not yet seen on a device: fresh Debian install, the official Claude installer step, `uninstall.sh`, long sessions. shellcheck has never run.

### Added
- `install.sh`, `doctor.sh`, `uninstall.sh`, `lib/distro-setup.sh`, empty `patches/`.
- `VERSION` file and `CLAUDE_TERMUX_VERSION` in `install.sh`; the version is recorded in `$PREFIX/etc/claude-termux.conf`.
- Claude Code pinned to 2.1.346 (Bun 1.5.0 panic on arm64 under PRoot in 2.1.347+).
