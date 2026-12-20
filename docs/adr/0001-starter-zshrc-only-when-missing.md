# Write the starter .zshrc only when none exists; never edit an existing one beyond the Atuin line

`setup.sh --dev` writes the starter .zshrc only on a Mac without a `.zshrc`. An existing `.zshrc`, from dotfiles or written by hand, is never rewritten or reordered: the script only appends the Atuin line when missing, and lists the shell tools the file does not mention.

Several tools must load in a set order (completion folders before compinit, fzf-tab after it, zsh-syntax-highlighting last), so appending their lines to the end of someone's file would break them silently. Rewriting it would destroy their configuration, and would show as drift for dotfiles managers such as chezmoi.

## Consequences

- The starter .zshrc is written once and then belongs to the person: later improvements in this repository do not reach Macs that already have it. Deleting or renaming `.zshrc` and running the script again gets the current one.
- A `.zshrc` created by another installer before setup counts as existing, so that Mac gets the list instead of the starter.
