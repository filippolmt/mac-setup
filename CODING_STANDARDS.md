# Coding standards

Judgement calls for reviewing changes; shellcheck (`.shellcheckrc`, every check on) covers the mechanical rules, and `CLAUDE.md` the bash 3.2 constraint.

## setup.sh

- Re-runs add nothing twice and remove nothing: they install what is missing and upgrade what is listed, with no `brew bundle cleanup` and no uninstall.
- Writes to the user's shell startup files go through `append_once`, in `${ZDOTDIR:-$HOME}`, and only when no line matches the check pattern. Those files may belong to the user's dotfiles (chezmoi), so the pattern should match the forms a user would write: for Atuin any line containing `atuin init zsh`.
- The one exception: the starter .zshrc (`zsh/starter.zshrc`) is copied whole to `${ZDOTDIR:-$HOME}/.zshrc`, only when no `.zshrc` exists, before the Oh My Zsh installer, which runs with the option that keeps it. An existing `.zshrc` is never rewritten or reordered ([ADR 0001](docs/adr/0001-starter-zshrc-only-when-missing.md)): what it does not mention gets a `Note:`, not an edit. A `.zshrc` symlink to a missing file is not written through.
- The Oh My Zsh folder rule is ours, written in `install_oh_my_zsh` and in the starter .zshrc: change both, `tests/shell-config.sh` checks they agree. The installer always gets `ZSH`, so its own default never decides the folder.
- The starter .zshrc loads every tool of the developer list that zsh has to load (the `# Shell:` group of `brewfiles/dev.Brewfile`, except chezmoi, which nothing loads). A tool added there needs its line in the starter and its name in `note_unmentioned_shell_tools`, except Atuin, whose line `append_once` adds anyway.
- Every write that a re-run could repeat gets a re-run assertion in `tests/`.
- Errors stop with `die` and a message that says what to do next. A step whose failure leaves the apps installed and only the shell or a helper less comfortable (folder permissions, an Oh My Zsh folder zsh cannot load, the toolbox bridge still on its old daemon) prints a `Warning:` that says what to do, and the run goes on. So does an app the script cannot install without the user (Xcode needs their App Store sign-in): the final `Done:` line then names it as missing.

## tests/

- Tests run `setup.sh` with brew, sudo, fdesetup and curl stubbed on `PATH`, `HOME` and `MAC_SETUP_TEST_BREW_PREFIX` in a temp dir, and `ZDOTDIR` and `ZSH` cleared or pointed inside it, so a developer's own files and Homebrew are never touched and the tests run on a Mac too.
- A new `tests/*.sh` needs no wiring: CI and pre-commit run every file in the folder.
