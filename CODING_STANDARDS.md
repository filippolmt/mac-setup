# Coding standards

Judgement calls for reviewing changes; shellcheck (`.shellcheckrc`, every check on) covers the mechanical rules.

## setup.sh

- Runs under macOS `/bin/bash` 3.2: bash 4+ features stop it on a fresh Mac.
- Re-runs install what is missing, upgrade what is listed and never remove anything: no `brew bundle cleanup`, no uninstall.
- Writes to the user's shell startup files go through `append_once`, in `${ZDOTDIR:-$HOME}`, and only when the line is missing. Those files may belong to the user's dotfiles (chezmoi): a line that is already there, in any form, is left alone.
- Every write that a re-run could repeat gets a re-run assertion in `tests/`.
- Errors stop with `die` and a message that says what to do next.

## tests/

- Tests run `setup.sh` with brew, sudo and fdesetup stubbed on `PATH`, `HOME` in a temp dir and `ZDOTDIR` cleared or pointed inside it, so a developer's own files are never written.
- A new `tests/*.sh` needs no wiring: CI and pre-commit run every file in the folder.
