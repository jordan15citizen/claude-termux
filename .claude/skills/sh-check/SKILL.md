---
name: sh-check
description: Verify shell changes in claude-termux (POSIX sh, syntax under sh and dash, bashism scan, stub-based test setup). Use after editing any .sh or .in file, before reporting a change done.
---

1. Syntax: `for f in install.sh doctor.sh device.sh clean.sh uninstall.sh style.sh lib/*.sh patches/*.sh; do [ -f "$f" ] && sh -n "$f" && dash -n "$f" || echo "FAIL $f"; done`
2. Templates: `lib/*.in` contain `@PREFIX@` placeholders; fill with sed (see install.sh) into the scratchpad, then `dash -n` the result.
3. Bashisms (must print nothing): `grep -nE '\[\[|\blocal\b|\bsource\b|<<<|\$\{[A-Za-z_]+/|==|function ' install.sh doctor.sh device.sh clean.sh uninstall.sh style.sh lib/*.sh lib/*.in`
4. shellcheck if present: `shellcheck -s sh <files>`. If absent, say it was not run.
5. Behaviour: put stub `getprop`, `proot-distro`, `curl`, `apt-get`, `pkg` in a scratchpad dir on PATH; set `PREFIX=<scratch>/com.termux` and `PD_BASE=<scratch>`; run under `dash`. Never run install.sh or apt against the host.
6. Report as "stub-tested only, not run on a device" unless the maintainer pasted real device output.
