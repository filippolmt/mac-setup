# Coding standards

Judgement calls for reviewing changes; shellcheck (`.shellcheckrc`, every check on) covers the mechanical rules, and `CLAUDE.md` the bash 3.2 constraint.

## setup.sh

- Re-runs add nothing twice and remove nothing: they install what is missing and upgrade what is listed, with no `brew bundle cleanup` and no uninstall.
- Writes to the user's shell startup files go through `append_once`, in `${ZDOTDIR:-$HOME}`, and only when no line matches the check pattern. Those files may belong to the user's dotfiles (chezmoi), so the pattern should match the forms a user would write: for Atuin any line containing `atuin init zsh`.
- The one exception: a third-party installer (Oh My Zsh) may write its own `.zshrc` template, only when the file is missing and with the option that keeps an existing one.
- Every write that a re-run could repeat gets a re-run assertion in `tests/`.
- Errors stop with `die` and a message that says what to do next.

## tests/

- Tests run `setup.sh` with brew, sudo and fdesetup stubbed on `PATH`, `HOME` in a temp dir and `ZDOTDIR` cleared or pointed inside it, so a developer's own files are never written.
- A new `tests/*.sh` needs no wiring: CI and pre-commit run every file in the folder.
