# mac-setup
One-command Mac setup with Homebrew

Installs a standard set of apps on a Mac with Apple Silicon (M1 or later). You do not need to know Homebrew: the script installs it if it is missing.

## Run

Open Terminal (Applications > Utilities > Terminal), paste this line and press Return:

```sh
curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash
```

Developers also get the developer apps with:

```sh
curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash -s -- --dev
```

## What you will be asked

- **Your Mac password**, once, at the start. NetBird installs a system service, so the script needs administrator rights. Terminal shows nothing while you type: type the password and press Return.
- **Open "Netbird UI"?** macOS may ask whether to open "Netbird UI". Click **Open**: setup waits until you do.

If Homebrew is not installed yet, the script installs it, together with Apple's Command Line Tools when they are missing. This needs no input from you but downloads a lot.

## How long it takes

From a few minutes on a Mac that already has Homebrew to roughly half an hour on a new Mac. It depends mostly on your internet connection.

## When it finishes

- **NetBird is installed but not connected.** Open Netbird UI from Applications and connect it yourself.
- If FileVault (disk encryption) is off, the script says so. Turn it on in System Settings > Privacy & Security > FileVault.

## Running it again

Run the same command any time. It installs what is missing and upgrades the listed apps. It never removes an app, including apps you installed yourself.

With `--dev` you do not need to: the script also starts `brew autoupdate`, which upgrades every Homebrew app once a day in the background (apps that update themselves, like Chrome, keep doing so). When an upgrade needs your Mac password, a password window appears. Check it with `brew autoupdate status`, stop it with `brew autoupdate stop`. The script starts it only when it was never set up, so it does not undo a stop or your own options. Upgrades can bring a new major version (for example of Node) and restart running apps or the NetBird connection.

## Apps

Base list (everyone):

- NetBird (command line and Netbird UI)
- Google Chrome
- KeepingYouAwake
- Maccy (clipboard history)
- The Unarchiver
- MonitorControl (external monitor brightness and volume)

Developer list (`--dev`, on top of the base list):

- Ghostty and iTerm2
- Herdr (app and command line)
- Orca
- VSCodium
- Docker Desktop. Open it once after setup: it creates `~/.docker/bin` (the `docker` command) and the shell completions on first launch.
- Claude Code
- proximo and toolbox. If you installed the toolbox bridge (`toolbox bridge install`), every `--dev` run installs it again, so its daemon restarts on the toolbox just installed or upgraded; its token is kept. The script never installs the bridge for you. If that fails, it prints a warning and goes on. After a `brew upgrade` outside the script, the next `toolbox shell` restarts the daemon itself.
- Meslo LG Nerd Font
- Xcode, from the App Store, when no Xcode is installed (under any name or folder). Sign in to the App Store app first: otherwise the script prints a warning, goes on, and its last line says Xcode is missing.
- Command-line tools: gh, lazygit, lazydocker, docker-compose, pre-commit, node, tmux, wget, rsync, bind (dig), doggo, telnet, wireguard-tools, fd, bat, eza, procs, dust, duf, btop, navi, fastfetch, mole, mas
- Shell: zsh, fzf, zoxide, starship, zsh-autosuggestions, zsh-syntax-highlighting, zsh-completions, fzf-tab, chezmoi, atuin. How they get loaded depends on your `.zshrc` (in `$ZDOTDIR` if set, otherwise `~`): see [The shell setup](#the-shell-setup).
- Oh My Zsh (not in Homebrew: the script runs its official installer), in `$ZSH` if set, otherwise in the installer's default folder (`$ZDOTDIR/ohmyzsh` when `ZDOTDIR` is set, else `~/.oh-my-zsh`), only if that folder does not exist yet. If you set `ZDOTDIR` and your `.zshrc` expects `~/.oh-my-zsh`, export `ZSH` before running the script, or Oh My Zsh lands where your `.zshrc` does not look. The installer keeps `.zshrc` and does not change the login shell. An existing folder is skipped, as Oh My Zsh updates itself; if it has no `oh-my-zsh.sh`, the script says so.

With `--dev` the script also removes group and other write from `/opt/homebrew/share`, and recursively from `share/zsh` (as the zsh-completions caveat says) and `share/zsh-completions`: otherwise zsh and Oh My Zsh reject the completion folders as insecure. If that fails, or Oh My Zsh cannot be installed, the script prints a warning and goes on.

### The shell setup

The script writes zsh's startup files in `$ZDOTDIR` if set, otherwise `~`. A `$ZDOTDIR` that does not exist yet is created; one that is not a full path, is a file, or is a symlink to a missing folder stops the script before it installs anything, with what to fix.

With `--dev`, what the script does with `.zshrc` depends on whether you already have one:

- **No `.zshrc`**: it writes the starter .zshrc, [`zsh/starter.zshrc`](zsh/starter.zshrc), which loads Oh My Zsh and every Shell tool above except chezmoi, in an order that works. It is written once and is yours from then on: a re-run never rewrites it, so later changes to the starter do not reach you. To get the current one, rename your `.zshrc` and run the script again. If the starter cannot be downloaded or written, the script warns and goes on, and the Oh My Zsh installer writes its own template instead.
- **A `.zshrc` already there** (your dotfiles, hand-written, or made by another installer): it is never rewritten or reordered. The script only appends the Atuin line if no line contains `atuin init zsh`, and at the end prints a `Note:` naming the tools the file does not mention (commented lines do not count), so you can copy their lines from the starter. If your dotfiles (chezmoi) manage `.zshrc`, put the Atuin line there and the file stays as it is.
- **A `.zshrc` symlink to a missing file** (dotfiles not applied yet): left alone, with a warning to restore its target and run the script again.

Why the script never edits an existing `.zshrc` beyond that: [ADR 0001](docs/adr/0001-starter-zshrc-only-when-missing.md).

Claude Code comes from the `claude-code@latest` cask, which conflicts with the stable `claude-code` cask. If the stable one is already installed, remove it first with `brew uninstall --cask claude-code`: your settings in `~/.claude` stay.

Docker Desktop needs a paid Docker subscription for commercial use in companies with 250 or more employees or US $10 million or more in annual revenue: see the [Docker Subscription Service Agreement](https://www.docker.com/legal/docker-subscription-service-agreement/).

## For maintainers

- The lists are `brewfiles/base.Brewfile` and `brewfiles/dev.Brewfile`.
- From a clone, `./setup.sh` (or `./setup.sh --dev`) uses the lists next to it and downloads nothing.
- Piped, the script downloads the lists from `MAC_SETUP_REF` (branch, tag or commit; default `main`). To test a branch: `curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/<branch>/setup.sh | MAC_SETUP_REF=<branch> bash`.
- Checks: `pre-commit run --all-files` runs shellcheck and every `tests/*.sh`. The tests stub Homebrew and point its prefix at a temp folder, so they run on a Mac with Homebrew too. CI runs the same hooks and the real setup on a macOS runner; `pre-commit install` runs them before each commit. Renovate keeps the GitHub Actions and the pre-commit hook versions up to date.
- Conventions for changes and reviews: `CODING_STANDARDS.md`.
