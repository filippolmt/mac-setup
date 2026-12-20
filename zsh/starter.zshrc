# Starter .zshrc from mac-setup (https://github.com/filippolmt/mac-setup).
# setup.sh --dev wrote it once, because this Mac had no .zshrc: it is yours now, and the
# script never rewrites it. To get a newer one, rename this file and run setup.sh --dev again.
#
# Order matters: completion folders before compinit (Oh My Zsh runs it), fzf before fzf-tab,
# fzf-tab before the other widgets, zsh-syntax-highlighting last.

# .zprofile sets HOMEBREW_PREFIX; the default covers shells that skip it.
: "${HOMEBREW_PREFIX:=/opt/homebrew}"

# Completion folders, including zsh-completions, before compinit.
fpath=("$HOMEBREW_PREFIX/share/zsh-completions" "$HOMEBREW_PREFIX/share/zsh/site-functions" $fpath)

# Oh My Zsh, in the folder setup.sh installs it in (the installer's default, too).
# No theme: starship draws the prompt.
if [[ -z $ZSH ]]; then
  if [[ -n $ZDOTDIR && $ZDOTDIR != "$HOME" ]]; then ZSH="$ZDOTDIR/ohmyzsh"; else ZSH="$HOME/.oh-my-zsh"; fi
fi
export ZSH
ZSH_THEME=""
plugins=(git)
if [[ -f $ZSH/oh-my-zsh.sh ]]; then
  source "$ZSH/oh-my-zsh.sh"
else
  # Without Oh My Zsh compinit would not run and Tab would not complete: say so and run it.
  print -u2 "Oh My Zsh not found in $ZSH: run mac-setup's setup.sh --dev again."
  autoload -Uz compinit && compinit
fi

# fzf: Ctrl-T for files, Alt-C for folders.
command -v fzf >/dev/null && source <(fzf --zsh)

# fzf-tab: Tab completion through fzf.
[[ -f $HOMEBREW_PREFIX/share/fzf-tab/fzf-tab.zsh ]] && source "$HOMEBREW_PREFIX/share/fzf-tab/fzf-tab.zsh"

# zoxide: `z <part of a path>` jumps to a folder you visited.
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"

# starship: the prompt.
command -v starship >/dev/null && eval "$(starship init zsh)"

# Atuin: Ctrl-R searches the shell history (replaces fzf's).
command -v atuin >/dev/null && eval "$(atuin init zsh)"

# zsh-autosuggestions, then zsh-syntax-highlighting last.
[[ -f $HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
  source "$HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
[[ -f $HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
  source "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
