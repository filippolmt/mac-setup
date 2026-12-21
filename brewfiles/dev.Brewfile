# Developer apps, installed on top of the base list with `setup.sh --dev`.
# greedy: true makes a re-run upgrade casks that otherwise update themselves.

tap "stablyai/orca"
tap "filippolmt/tap"
cask "ghostty", greedy: true
cask "iterm2", greedy: true
cask "herdr-app", greedy: true
# Full name on purpose: the bare `orca` cask is an unrelated Plotly package.
cask "stablyai/orca/orca", trusted: true, greedy: true
cask "vscodium", greedy: true
cask "docker-desktop", greedy: true
cask "claude-code@latest"
cask "filippolmt/tap/proximo", trusted: true
cask "filippolmt/tap/toolbox", trusted: true
cask "font-meslo-lg-nerd-font"

# Command-line tools
brew "gh"
brew "glab"
brew "lazygit"
brew "lazydocker"
brew "docker-compose"
brew "pre-commit"
brew "node"
brew "tmux"
brew "herdr"
brew "wget"
brew "rsync"
brew "bind"
brew "doggo"
brew "telnet"
brew "wireguard-tools"
brew "fd"
brew "bat"
brew "eza"
brew "procs"
brew "dust"
brew "duf"
brew "btop"
brew "navi"
brew "fastfetch"
brew "mole"
# setup.sh --dev installs Xcode with it.
brew "mas"

# Shell: the tools zsh loads (chezmoi aside). setup.sh --dev writes the starter .zshrc that loads
# them when there is no .zshrc, otherwise only notes the ones it does not mention.
brew "zsh"
brew "fzf"
brew "zoxide"
brew "starship"
brew "zsh-autosuggestions"
brew "zsh-syntax-highlighting"
brew "zsh-completions"
brew "fzf-tab"
brew "chezmoi"
# setup.sh --dev also appends the line that loads Atuin to .zshrc.
brew "atuin"

# Upgrades: setup.sh --dev starts `brew autoupdate` once, a daily upgrade of these lists.
tap "domt4/autoupdate", trusted: { command: "autoupdate" }
# The password prompt for the cask upgrades that need sudo (brew autoupdate --sudo).
brew "pinentry-mac"
