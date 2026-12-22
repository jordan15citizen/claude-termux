---
name: sh-check
description: Verify changes to claude-termux, Python and sh (tests in a fake Termux, sh syntax, bashism scan). Use after editing any .py, .sh or .in file, before reporting a change done.
---

1. `python3 test.py`: everything has to pass; on a failure read `logs/error.log`. It also checks the syntax of all files, and runs shellcheck if there is one. If there is none, say it was not run.
2. Bashisms (must print nothing): `grep -nE '\[\[|\blocal [a-z]|\bsource\b|<<<|\$\{[A-Za-z_]+/|==|function ' install.sh doctor.sh claude_termux/files/claude-here.in patches/*.sh`
3. Only the standard library: `grep -hE '^ *(import|from) ' claude_termux/*.py | sort -u`
4. Output or menu changed: look at it in a pseudo-terminal at 40 and 80 columns.
5. Never run install.sh or apt against the host.
6. Report as "stub-tested only, not run on a device" unless the maintainer pasted real device output or it is in `logs/`.
