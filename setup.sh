#!/bin/bash
# Installs the base app list with Homebrew; --dev adds the developer list.
# Also makes zsh load Homebrew (.zprofile) and, with --dev, Atuin (.zshrc), in $ZDOTDIR or ~.
# With --dev it also installs Oh My Zsh when its folder is missing, keeping an existing .zshrc.
# Re-runs install what is missing, upgrade what is listed and never remove anything.
#
# Run from a clone (./setup.sh) to use the lists next to the script, or piped:
#   curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/filippolmt/mac-setup/main/setup.sh | bash -s -- --dev
# Piped, the lists are downloaded from MAC_SETUP_REF (branch, tag or commit; default main).
set -euo pipefail

die() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

# Sets list_path to a list in brewfiles/: the local copy, or a download when piped.
# A global, not stdout: inside $(…) bash would turn off set -e for the function.
list_file() {
  if [[ -z "${tmp_dir}" ]]; then
    list_path="${script_dir}/brewfiles/$1"
    return
  fi
  local url="https://raw.githubusercontent.com/filippolmt/mac-setup/${ref}/brewfiles/$1"
  curl -fsSL "${url}" -o "${tmp_dir}/$1" || die "Could not download the app list from ${url}. See the curl error above, then run the command again."
  list_path="${tmp_dir}/$1"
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

# Installs Oh My Zsh in the installer's default folder ($ZSH, else $ZDOTDIR/ohmyzsh when ZDOTDIR
# is set and is not ~, else ~/.oh-my-zsh), only when nothing is there yet: an existing folder is
# skipped (Oh My Zsh updates itself) and the installer would stop with an error on it anyway.
# One without oh-my-zsh.sh is still skipped, with a warning: zsh cannot load it.
# KEEP_ZSHRC keeps an existing .zshrc (chezmoi); with none, the installer writes its template.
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

# Everything runs from main, called on the last line: piped, bash has then read the whole
# script before any command can consume the rest of stdin.
main() {
  local lists=(base) dev=false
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

  local source="${BASH_SOURCE[0]:-}"
  if [[ -n "${source}" && -f "${source}" ]]; then
    script_dir="$(cd "$(dirname "${source}")" && pwd)"
  else
    tmp_dir="$(mktemp -d)"
  fi

  local list brewfile brewfiles=()
  for list in "${lists[@]}"; do
    list_file "${list}.Brewfile"
    brewfile="${list_path}"
    [[ -f "${brewfile}" ]] || die "App list not found: ${brewfile}"
    brewfiles+=("${brewfile}")
  done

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
  local zdotdir="${ZDOTDIR:-${HOME}}"
  append_once "${zdotdir}/.zprofile" "eval \"\\\$(${brew_prefix}/bin/brew shellenv[^\"]*)\"" "eval \"\$(${brew_prefix}/bin/brew shellenv)\""

  # Never call `brew bundle cleanup`: apps outside the lists must stay.
  for brewfile in "${brewfiles[@]}"; do
    echo "Installing the apps from ${brewfile}"
    brew bundle install --file "${brewfile}" ||
      die "Some apps failed to install (see the brew output above). Fix the cause and run this script again."
  done

  if ${dev}; then
    # After brew bundle, which can leave share/ group-writable.
    secure_zsh_completions "${brew_prefix}"
    # Before the Atuin line: with no .zshrc yet, the installer writes its template first.
    install_oh_my_zsh

    # Atuin replaces the shell history search only once zsh loads it.
    # The command -v guard keeps new shells quiet if atuin is later uninstalled.
    append_once "${zdotdir}/.zshrc" 'atuin init zsh' "command -v atuin >/dev/null && eval \"\$(atuin init zsh)\""
  fi

  echo "Done: every app is installed (lists: ${lists[*]})."

  # Read-only check: never change FileVault. isactive exits 0 = on, 1 = off, 2 = on but busy, other = error.
  local filevault_rc=0
  fdesetup isactive >/dev/null 2>&1 || filevault_rc=$?
  case ${filevault_rc} in
    0 | 2) ;;
    1) echo "Warning: FileVault is off, so this Mac's disk is not encrypted."
       echo "Turn it on in System Settings > Privacy & Security > FileVault." ;;
    *) echo "Note: Could not check FileVault (fdesetup exit code ${filevault_rc}). Check it in System Settings > Privacy & Security > FileVault." ;;
  esac

  echo "NetBird is installed but not connected to any network: open Netbird UI from Applications and connect it yourself."
}

main "$@"
