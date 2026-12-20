# mac-setup

Sets up a Mac with the apps and command-line tools in daily use, for people with or without their own dotfiles.

## Language

**Base list**:
The apps every Mac gets.
_Avoid_: default list, core apps

**Developer list**:
The apps and command-line tools added on top of the base list for development work.
_Avoid_: dev apps, extras

**Dotfiles**:
A person's own shell and tool configuration, kept outside this repository (for example with chezmoi).
_Avoid_: config, rc files

**Starter .zshrc**:
The complete `.zshrc` this repository offers to a Mac that has none, loading every shell tool of the developer list in a working order.
_Avoid_: template, default zshrc

**Oh My Zsh template**:
The `.zshrc` that the Oh My Zsh installer writes when none exists. A Mac ends up with it only when the starter .zshrc could not be had.
_Avoid_: starter
