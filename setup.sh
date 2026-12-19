#!/bin/bash
# Installs the base app list with Homebrew. Re-runs install what is missing,
# upgrade what is listed and never remove anything.
set -euo pipefail

die() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
brewfile="$script_dir/brewfiles/base.Brewfile"

command -v brew >/dev/null || die "Homebrew is not installed. Install it from https://brew.sh and run this script again."
[[ -f "$brewfile" ]] || die "App list not found: $brewfile"

echo "Installing the base apps from $brewfile"
# Never call `brew bundle cleanup`: apps outside the list must stay.
brew bundle install --file "$brewfile" ||
  die "Some apps failed to install (see the brew output above). Fix the cause and run this script again."

echo "Done: every app in the base list is installed."
