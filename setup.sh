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

echo "NetBird installs a system service: enter your Mac password if asked."
echo "If macOS asks whether to open \"Netbird UI\", click Open: setup waits until you do."
sudo -v || die "Administrator access is required to install the apps."
# Keep the sudo credential fresh until this script exits, so installs never stall on an expired prompt.
while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done 2>/dev/null &
keepalive_pid=$!
trap 'kill "$keepalive_pid" 2>/dev/null' EXIT

echo "Installing the base apps from $brewfile"
# Never call `brew bundle cleanup`: apps outside the list must stay.
brew bundle install --file "$brewfile" ||
  die "Some apps failed to install (see the brew output above). Fix the cause and run this script again."

echo "Done: every app in the base list is installed."
