# Publishing notes (maintainer)

Nothing here runs automatically. Do each step by hand, and only when you mean to publish.

## Bump the version

1. Pick the number (SemVer): patch for fixes, minor for new behaviour, major for breaking changes to env vars or file locations.
2. Change it in **three** places: `VERSION`, `CLAUDE_TERMUX_VERSION` in `install.sh`, and a new dated section in `CHANGELOG.md` (move items out of `[Unreleased]`).
3. If the Claude Code pin changed, update the README section "Why the version is pinned" in the same commit.
4. Check syntax: `for f in install.sh doctor.sh uninstall.sh lib/*.sh patches/*.sh; do sh -n "$f" && dash -n "$f"; done`
5. Run shellcheck if you can (`shellcheck -s sh ...`). Never run so far; say so in the release notes if still true.

## Commit and tag

```sh
git commit -am "Release X.Y.Z"
git tag -a vX.Y.Z -m "claude-termux X.Y.Z"
```

Commits use the repo-local GitHub noreply identity (`git config user.email`). Put no email address in files.

## Push (needs your explicit decision)

```sh
git push origin main
git push origin vX.Y.Z
```

Optional GitHub release, using the changelog section as the notes:

```sh
gh release create vX.Y.Z --title "claude-termux X.Y.Z" --notes-file <(sed -n '/^## \[X.Y.Z\]/,/^## \[/p' CHANGELOG.md | sed '$d')
```

Never `cat` or commit `~/.config/gh/hosts.yml` (it holds the token in plain text).

## Pinned installs

Users can install a fixed release instead of `main`:

```sh
curl -fsSL https://raw.githubusercontent.com/jordan15citizen/claude-termux/vX.Y.Z/install.sh | CLAUDE_TERMUX_REF=vX.Y.Z sh
```

## Release zip

```sh
git archive --format=zip --prefix=claude-termux-X.Y.Z/ -o claude-termux-X.Y.Z.zip vX.Y.Z
```

`git archive` ships only tracked files (no `.git`, no credentials). Attach the zip to the GitHub release if wanted.

## Release notes checklist

- What changed (from CHANGELOG).
- Which Claude Code version is pinned.
- Tested on: device, Android, Termux versions, or "not tested on a device".
