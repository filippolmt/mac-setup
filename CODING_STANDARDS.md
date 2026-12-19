# Coding standards

Judgement calls for reviewing changes; shellcheck (`.shellcheckrc`, every check on) covers the mechanical rules, and `CLAUDE.md` the bash 3.2 constraint.

## setup.sh

- Re-runs add nothing twice and remove nothing: they install what is missing and upgrade what is listed, with no `brew bundle cleanup` and no uninstall.
- Writes to the user's shell startup files go through `append_once`, in `${ZDOTDIR:-$HOME}`, and only when no line matches the check pattern. Those files may belong to the user's dotfiles (chezmoi), so the pattern should match the forms a user would write: for Atuin any line containing `atuin init zsh`.
- The one exception: a third-party installer (Oh My Zsh) may write its own `.zshrc` template in `${ZDOTDIR:-$HOME}`, only when the file is missing and with the option that keeps an existing one.
- Every write that a re-run could repeat gets a re-run assertion in `tests/`.
- Errors stop with `die` and a message that says what to do next. A step whose failure leaves the apps installed and only the shell less comfortable (folder permissions, an Oh My Zsh folder zsh cannot load) prints a `Warning:` that says what to do, and the run goes on.

## tests/

- Tests run `setup.sh` with brew, sudo, fdesetup and curl stubbed on `PATH`, `HOME` and `MAC_SETUP_TEST_BREW_PREFIX` in a temp dir, and `ZDOTDIR` and `ZSH` cleared or pointed inside it, so a developer's own files and Homebrew are never touched and the tests run on a Mac too.
- A new `tests/*.sh` needs no wiring: CI and pre-commit run every file in the folder.
