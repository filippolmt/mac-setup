#!/bin/bash
# Installs the base app list with Homebrew; --dev adds the developer list.
# Re-runs install what is missing, upgrade what is listed and never remove anything.
set -euo pipefail

die() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

lists=(base)
if [[ $# -eq 1 && $1 == --dev ]]; then
  lists+=(dev)
elif [[ $# -ne 0 ]]; then
  printf 'Usage: setup.sh [--dev]\n  --dev  also install the developer apps\n' >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

command -v brew >/dev/null || die "Homebrew is not installed. Install it from https://brew.sh and run this script again."
for list in "${lists[@]}"; do
  [[ -f "$script_dir/brewfiles/$list.Brewfile" ]] || die "App list not found: $script_dir/brewfiles/$list.Brewfile"
done

echo "NetBird installs a system service: enter your Mac password if asked."
echo "If macOS asks whether to open \"Netbird UI\", click Open: setup waits until you do."
sudo -v || die "Administrator access is required to install the apps."
# Keep the sudo credential fresh until this script exits, so installs never stall on an expired prompt.
while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done >/dev/null 2>&1 &
keepalive_pid=$!
trap 'kill "$keepalive_pid" 2>/dev/null' EXIT

# Never call `brew bundle cleanup`: apps outside the lists must stay.
for list in "${lists[@]}"; do
  echo "Installing the $list apps from $script_dir/brewfiles/$list.Brewfile"
  brew bundle install --file "$script_dir/brewfiles/$list.Brewfile" ||
    die "Some apps failed to install (see the brew output above). Fix the cause and run this script again."
done

echo "Done: every app is installed (lists: ${lists[*]})."

# Read-only check: never change FileVault. isactive exits 0 = on, 1 = off, 2 = on but busy, other = error.
filevault_rc=0
fdesetup isactive >/dev/null 2>&1 || filevault_rc=$?
case $filevault_rc in
  0 | 2) ;;
  1) echo "Warning: FileVault is off, so this Mac's disk is not encrypted."
     echo "Turn it on in System Settings > Privacy & Security > FileVault." ;;
  *) echo "Note: Could not check FileVault (fdesetup exit code $filevault_rc). Check it in System Settings > Privacy & Security > FileVault." ;;
esac

echo "NetBird is installed but not connected to any network: open Netbird UI from Applications and connect it yourself."
