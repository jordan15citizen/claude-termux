---
name: release
description: Prepare a claude-termux version bump locally (VERSION, install.sh, CHANGELOG, README). Use only when the maintainer asks for a release. Never pushes.
---

Follow PUBLISHING.md. Version lives in three places that must match: `VERSION`, `CLAUDE_TERMUX_VERSION` in `install.sh`, and a new dated `## [X.Y.Z] - YYYY-MM-DD` section in `CHANGELOG.md` (move items out of `[Unreleased]`).

1. Run the sh-check skill first.
2. Make the three edits; grep to confirm `git grep -n "0\.4\.1"` style leftovers are gone.
3. Commit locally only if asked, message `Release X.Y.Z: <summary>`, with the harness attribution line. Confirm `git config user.email` is the GitHub noreply address (CLAUDE.md rule 6) before committing.
4. Do not push, tag or publish without an explicit yes in this session (CLAUDE.md rule 1).
