#!/bin/bash
# Installs the base app list with Homebrew; --dev adds the developer list.
# Also makes zsh load Homebrew (.zprofile), in $ZDOTDIR or ~ (a missing $ZDOTDIR is created). With --dev it installs Oh My Zsh
# when its folder is missing and writes the starter .zshrc (zsh/starter.zshrc) when there is no
# .zshrc; an existing .zshrc only gets the Atuin line, and a note on the shell tools it misses.
# With --dev every run also runs `toolbox bridge install` where the bridge is already installed,
# and installs Xcode from the App Store when it is missing.
# Re-runs install what is missing, upgrade what is listed and never remove anything.
#
# Run from a clone (./setup.sh) to use the lists next to the script, or piped:
#   curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash -s -- --dev
# Piped, the lists are downloaded from MAC_SETUP_REF (branch, tag or commit; default main).
# With --dev it also starts `brew autoupdate` (a daily upgrade of every Homebrew app) unless it is
# already configured, so the apps stay current between runs.
set -euo pipefail

die() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

# Usage: repo_file fatal|warn PATH DESCRIPTION
# Sets repo_path to the file at PATH in this repository: the local copy, or a download from
# MAC_SETUP_REF when piped. repo_source is where a person can read it: the local path, or the
# download URL. When the file cannot be had, fatal stops with die; warn prints a Warning:
# and leaves repo_path empty, for a file the apps do not depend on.
# Globals, not stdout: inside $(…) bash would turn off set -e for the function.
repo_file() {
  local on_failure="$1" message=""
  if [[ -z "${tmp_dir}" ]]; then
    repo_path="${script_dir}/$2"
    repo_source="${repo_path}"
    [[ -f "${repo_path}" ]] ||
      message="Could not find $3 at ${repo_path}. Update your clone (git pull) or run the piped command instead."
  else
    repo_source="https://raw.githubusercontent.com/filippolmt/mac-setup/${ref}/$2"
    repo_path="${tmp_dir}/$(basename "$2")"
    curl -fsSL "${repo_source}" -o "${repo_path}" ||
      message="Could not download $3 from ${repo_source}. See the curl error above, then run the command again."
  fi
  [[ -n "${message}" ]] || return 0
  [[ "${on_failure}" == warn ]] || die "${message}"
  echo "Warning: ${message}"
  repo_path=""
}

# Copies the starter .zshrc ($2) to .zshrc ($1), only when there is none: an existing one
# (dotfiles, hand-written, another installer's) is never rewritten. See
# docs/adr/0001-starter-zshrc-only-when-missing.md. With no starter ($2 empty: its download
# failed and was reported) or a failed copy, the run goes on: the apps are installed.
write_starter_zshrc() {
  [[ ! -e "$1" && ! -L "$1" && -n "$2" ]] || return 0
  if cp "$2" "$1"; then
    echo "Wrote the starter .zshrc to $1: it loads Oh My Zsh and the shell tools."
  else
    echo "Warning: could not write the starter .zshrc to $1 (see the error above). Fix the cause and run this script again."
  fi
}

# Prints a Note: naming the shell tools that .zshrc ($1) does not mention, ignoring commented
# lines, and where to read the starter .zshrc ($2). A mention in any form is enough (`zoxide
# init`, Oh My Zsh's `plugins=(... zoxide)`, a plugin manager): whether and in which order they
# load is the person's. Oh My Zsh counts only through oh-my-zsh.sh, the file that loads it.
# Not listed: Atuin, whose line setup.sh appends itself, and chezmoi, which nothing loads.
note_unmentioned_shell_tools() {
  local text missing=() tool
  text="$(grep -v '^[[:space:]]*#' "$1" 2>/dev/null || true)"
  grep -q 'oh-my-zsh\.sh' <<<"${text}" || missing+=("Oh My Zsh")
  for tool in zsh-completions fzf fzf-tab zoxide starship zsh-autosuggestions zsh-syntax-highlighting; do
    # The name as a word: fzf-tab does not count as fzf.
    grep -Eq "(^|[^[:alnum:]_-])${tool}([^[:alnum:]_-]|\$)" <<<"${text}" || missing+=("${tool}")
  done
  [[ ${#missing[@]} -gt 0 ]] || return 0
  local names
  names="$(printf '%s, ' "${missing[@]}")"
  echo "Note: $1 does not mention ${names%, }. The starter .zshrc shows their lines in a working order: $2"
}

# Makes sure the folder zsh reads its startup files from ($1, ZDOTDIR or ~) can be written to.
# A ZDOTDIR that does not exist yet (dotfiles not applied) is created, as the Oh My Zsh installer
# does. A relative path, a file, or a symlink to a missing folder stops the run: creating or
# writing there would put the files where zsh does not look, or create the dotfiles' target.
prepare_zdotdir() {
  [[ "$1" == /* ]] ||
    die "ZDOTDIR is '$1', not a full path, so zsh would look for it from whatever folder it starts in. Set it to a full path, or unset it, and run this script again."
  [[ ! -d "$1" ]] || return 0
  if [[ -L "$1" ]]; then
    die "ZDOTDIR $1 is a symlink to a missing folder. Restore its target (for example with chezmoi apply) and run this script again."
  elif [[ -e "$1" ]]; then
    die "ZDOTDIR $1 is a file, not a folder. Make it a folder, or unset ZDOTDIR, and run this script again."
  fi
  mkdir -p "$1" ||
    die "Could not create ZDOTDIR $1 (see the error above). Create it, or unset ZDOTDIR, and run this script again."
  echo "Created ZDOTDIR $1: zsh reads its startup files from there."
}

# Appends line ($3) to file ($1) unless a line matches the grep pattern ($2).
# Adds a newline first when the file does not end with one, so line never joins the last line.
append_once() {
  grep -qs "$2" "$1" && return
  local last_char=""
  [[ ! -s "$1" ]] || last_char="$(tail -c 1 "$1")"
  if [[ -n "${last_char}" ]]; then
    printf '\n' >>"$1"
  fi
  printf '%s\n' "$3" >>"$1"
}

# Usage: run_installer fatal|warn NAME URL COMMAND...
# Downloads the installer NAME from URL and runs COMMAND with the installer's text appended as
# its last argument, as in `bash -c "<text>"`. On failure, fatal stops the script with die and
# warn prints a Warning: and returns, for an installer the apps do not depend on.
run_installer() {
  local on_failure="$1" name="$2" url="$3" installer message=""
  shift 3
  if ! installer="$(curl -fsSL "${url}")"; then
    message="Could not download the ${name} installer. Check the internet connection and run this script again."
  elif ! "$@" "${installer}"; then
    message="The ${name} installer failed (see its output above). Fix the cause and run this script again."
  fi
  [[ -n "${message}" ]] || return 0
  [[ "${on_failure}" == warn ]] || die "${message}"
  echo "Warning: ${message}"
}

# Removes group and other write from Homebrew's zsh folders ($1 is the prefix): share, and
# share/zsh as the zsh-completions caveat says, plus share/zsh-completions, which a .zshrc adds to
# fpath too. compinit, and Oh My Zsh on startup, reject writable completion folders as insecure.
# A failure only warns: the apps are installed, zsh just keeps warning.
secure_zsh_completions() {
  [[ -d "$1/share/zsh" ]] || return 0
  local folders=("$1/share/zsh")
  [[ ! -d "$1/share/zsh-completions" ]] || folders+=("$1/share/zsh-completions")
  chmod go-w "$1/share" && chmod -R go-w "${folders[@]}" && return
  echo "Warning: could not remove group and other write from $1/share and ${folders[*]};"
  echo "zsh may call its completion folders insecure. Fix their permissions and run this script again."
}

# Installs Oh My Zsh in its folder: $ZSH, else $ZDOTDIR/ohmyzsh when ZDOTDIR is set and is not ~,
# else ~/.oh-my-zsh. This rule is ours: it matches the installer's default, so a hand-made install
# is found, but the installer always gets ZSH and never picks another folder. zsh/starter.zshrc
# repeats it, and tests/shell-config.sh checks the two agree.
# Installs only when nothing is there yet: an existing folder is skipped (Oh My Zsh updates
# itself) and the installer would stop with an error on it anyway.
# One without oh-my-zsh.sh is still skipped, with a warning: zsh cannot load it.
# KEEP_ZSHRC keeps .zshrc: an existing one, or the starter .zshrc written just before.
install_oh_my_zsh() {
  local omz_dir="${HOME}/.oh-my-zsh"
  [[ -z "${ZDOTDIR:-}" || "${ZDOTDIR}" == "${HOME}" ]] || omz_dir="${ZDOTDIR}/ohmyzsh"
  omz_dir="${ZSH:-${omz_dir}}"
  # -L too: a broken symlink fails -e but is still in the installer's way.
  if [[ -e "${omz_dir}" || -L "${omz_dir}" ]]; then
    [[ -f "${omz_dir}/oh-my-zsh.sh" ]] && return
    echo "Warning: ${omz_dir} exists but has no oh-my-zsh.sh, so zsh cannot load Oh My Zsh."
    echo "Move it away and run this script again to reinstall Oh My Zsh."
    return
  fi
  echo "Installing Oh My Zsh in ${omz_dir}"
  run_installer warn "Oh My Zsh" https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh \
    env ZSH="${omz_dir}" KEEP_ZSHRC=yes RUNZSH=no CHSH=no sh -c
}

readonly xcode_app_id=497799835  # Xcode's App Store id

# Sets xcode_found: Xcode under any name or folder (Xcode-beta.app, xcodes' Xcode-16.4.app,
# ~/Applications), found by bundle id through Spotlight; /Applications/Xcode.app also when
# Spotlight is off. MAC_SETUP_TEST_APPLICATIONS is for tests/ only.
find_xcode() {
  local spotlight=""
  spotlight="$(mdfind "kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'" 2>/dev/null)" || true
  xcode_found=false
  if [[ -d "${MAC_SETUP_TEST_APPLICATIONS:-/Applications}/Xcode.app" || -n "${spotlight}" ]]; then
    xcode_found=true
  fi
}

# Everything runs from main, called on the last line: piped, bash has then read the whole
# script before any command can consume the rest of stdin.
main() {
  local lists=(base) dev=false xcode_missing=false
  if [[ $# -eq 1 && $1 == --dev ]]; then
    lists+=(dev)
    dev=true
  elif [[ $# -ne 0 ]]; then
    printf 'Usage: setup.sh [--dev]\n  --dev  also install the developer apps\n' >&2
    exit 2
  fi
  local arch
  arch="$(uname -m)"
  [[ "${arch}" == arm64 ]] || die "This script supports only Apple Silicon Macs (this one is ${arch})."

  ref="${MAC_SETUP_REF:-main}"
  tmp_dir=""
  keepalive_pid=""
  trap '[[ -z "$keepalive_pid" ]] || kill "$keepalive_pid" 2>/dev/null; [[ -z "$tmp_dir" ]] || rm -rf "$tmp_dir"' EXIT

  # From a clone when BASH_SOURCE is a file with brewfiles/ next to it. Piped, bash 3.2 leaves
  # BASH_SOURCE empty but bash 5 (e.g. `| /opt/homebrew/bin/bash`) sets it to bash's own path.
  local source="${BASH_SOURCE[0]:-}"
  if [[ -n "${source}" && -f "${source}" && -d "$(dirname "${source}")/brewfiles" ]]; then
    script_dir="$(cd "$(dirname "${source}")" && pwd)"
  else
    tmp_dir="$(mktemp -d)"
  fi

  local list brewfile brewfiles=()
  for list in "${lists[@]}"; do
    repo_file fatal "brewfiles/${list}.Brewfile" "the app list"
    brewfiles+=("${repo_path}")
  done
  local starter="" starter_source=""
  if ${dev}; then
    repo_file warn zsh/starter.zshrc "the starter .zshrc"
    starter="${repo_path}"
    starter_source="${repo_source}"
  fi

  # zsh reads its startup files from ZDOTDIR, else ~. Checked before anything is installed.
  local zdotdir="${ZDOTDIR:-${HOME}}"
  local zshrc="${zdotdir}/.zshrc"
  prepare_zdotdir "${zdotdir}"

  echo "NetBird installs a system service: enter your Mac password if asked."
  echo "If macOS asks whether to open \"Netbird UI\", click Open: setup waits until you do."
  sudo -v || die "Administrator access is required to install the apps."
  # Keep the sudo credential fresh until this script exits, so installs never stall on an expired prompt.
  while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done >/dev/null 2>&1 &
  keepalive_pid=$!
  disown  # piped, bash would print "Terminated" when the trap kills it

  # shortcut: Apple Silicon only (/opt/homebrew), add /usr/local if Intel Macs are ever supported.
  # MAC_SETUP_TEST_BREW_PREFIX is for tests/ only: it keeps them away from a real Homebrew.
  local brew_prefix="${MAC_SETUP_TEST_BREW_PREFIX:-/opt/homebrew}"
  if [[ ! -x "${brew_prefix}/bin/brew" ]]; then
    echo "Installing Homebrew (and the Xcode Command Line Tools if missing): this can take several minutes."
    # Non-interactive: the installer never prompts (with a piped stdin it would switch to this mode anyway)
    # and relies on the sudo credential cached above.
    run_installer fatal Homebrew https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh env NONINTERACTIVE=1 /bin/bash -c
  fi
  local shellenv
  # Not fatal: the stub tests have no brew at this path, and a real failure stops at brew bundle below.
  shellenv="$("${brew_prefix}/bin/brew" shellenv)" || true
  eval "${shellenv}"

  # Load Homebrew in new Terminal windows. Same check as the installer's, so a `shellenv zsh` line counts too.
  append_once "${zdotdir}/.zprofile" "eval \"\\\$(${brew_prefix}/bin/brew shellenv[^\"]*)\"" "eval \"\$(${brew_prefix}/bin/brew shellenv)\""

  # Never call `brew bundle cleanup`: apps outside the lists must stay.
  for brewfile in "${brewfiles[@]}"; do
    echo "Installing the apps from ${brewfile}"
    brew bundle install --file "${brewfile}" ||
      die "Some apps failed to install (see the brew output above). Fix the cause and run this script again."
  done

  # A .zshrc symlink to a missing file (dotfiles not applied yet) is left alone: writing
  # through it would create the dotfiles' target, and zsh reads nothing from it anyway.
  local zshrc_broken=false
  if [[ -L "${zshrc}" && ! -e "${zshrc}" ]]; then
    zshrc_broken=true
  fi

  if ${dev}; then
    # After brew bundle, which can leave share/ group-writable.
    secure_zsh_completions "${brew_prefix}"
    # Before Oh My Zsh, whose installer keeps it, and before the Atuin line, which it already has.
    write_starter_zshrc "${zshrc}" "${starter}"
    install_oh_my_zsh

    # Only when never configured: start fails if it already runs, and a stopped or changed
    # setup is the user's choice. No --greedy: those casks update themselves. No --immediate:
    # this run has just upgraded everything.
    local autoupdate_status=""
    autoupdate_status="$(brew autoupdate status 2>&1)" || true
    if grep -qF "Autoupdate is not configured" <<<"${autoupdate_status}"; then
      brew autoupdate start 1d --upgrade --cleanup --sudo ||
        echo "Warning: brew autoupdate start failed (see the error above), so apps upgrade only when this script runs. Fix the cause and run this script again."
    fi

    # Atuin replaces the shell history search only once zsh loads it.
    # The command -v guard keeps new shells quiet if atuin is later uninstalled.
    if ! ${zshrc_broken}; then
      append_once "${zshrc}" 'atuin init zsh' "command -v atuin >/dev/null && eval \"\$(atuin init zsh)\""
    fi

    # Only where the bridge is already installed: toolbox keeps it opt-in. toolbox shell restarts a
    # daemon older than its CLI anyway; this restarts it now, and points a LaunchAgent that runs
    # another binary back to Homebrew's toolbox. Re-running keeps the bridge's token.
    # By path, like brew: tests never reach a real toolbox.
    local bridge_status=""
    bridge_status="$("${brew_prefix}/bin/toolbox" bridge status 2>/dev/null)" || true
    if grep -q '^agent installed: *true$' <<<"${bridge_status}"; then
      "${brew_prefix}/bin/toolbox" bridge install ||
        echo "Warning: toolbox bridge install failed (see the error above). Fix the cause and run this script again."
    fi

    # Xcode is a dev app but no `mas "Xcode"` Brewfile line: brew bundle runs mas without sudo, and
    # mas 7 installs only as root. get, not install: install works only for apps the Apple ID has
    # already got. Only when missing: the App Store updates it afterwards. Checked again after mas,
    # whose exit code alone is not trusted to mean the app is there.
    find_xcode
    if ! ${xcode_found}; then
      echo "Installing Xcode from the App Store: this downloads several GB."
      sudo "${brew_prefix}/bin/mas" get "${xcode_app_id}" || true
      find_xcode
      if ! ${xcode_found}; then
        xcode_missing=true
        echo "Warning: Xcode is not installed (see the mas output above). Sign in to the App Store app,"
        echo "check the network and the free disk space, then run this script again."
      fi
    fi
  fi

  if ${xcode_missing}; then
    echo "Done: every app is installed except Xcode, see the warning above (lists: ${lists[*]})."
  else
    echo "Done: every app is installed (lists: ${lists[*]})."
  fi

  # Read-only check: never change FileVault. isactive exits 0 = on, 1 = off, 2 = on but busy, other = error.
  local filevault_rc=0
  fdesetup isactive >/dev/null 2>&1 || filevault_rc=$?
  case ${filevault_rc} in
    0 | 2) ;;
    1) echo "Warning: FileVault is off, so this Mac's disk is not encrypted."
       echo "Turn it on in System Settings > Privacy & Security > FileVault." ;;
    *) echo "Note: Could not check FileVault (fdesetup exit code ${filevault_rc}). Check it in System Settings > Privacy & Security > FileVault." ;;
  esac

  if ${dev} && ${zshrc_broken}; then
    echo "Warning: ${zshrc} is a symlink to a missing file, so zsh loads nothing from it and this script left it alone."
    echo "Restore its target (for example with chezmoi apply) and run this script again."
  elif ${dev}; then
    note_unmentioned_shell_tools "${zshrc}" "${starter_source}"
  fi
  echo "NetBird is installed but not connected to any network: open Netbird UI from Applications and connect it yourself."
}

main "$@"
