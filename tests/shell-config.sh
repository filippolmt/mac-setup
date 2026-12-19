#!/bin/bash
# Checks what setup.sh writes to ~/.zprofile and ~/.zshrc, with brew, sudo and fdesetup stubbed on PATH.
set -euo pipefail

if [[ -e /opt/homebrew/bin/brew ]]; then
  echo "tests/shell-config.sh is meant for Linux/CI: /opt/homebrew/bin/brew exists, so setup.sh would run the real Homebrew." >&2
  exit 1
fi

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"$stubs/$cmd"; done
printf '#!/bin/sh\necho true\n' >"$stubs/curl"
printf '#!/bin/sh\necho arm64\n' >"$stubs/uname"
chmod +x "$stubs"/*

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
run() { HOME="$stubs" PATH="$stubs:$PATH" "$repo/setup.sh" "$@" >"$stubs/out" 2>&1 || fail "setup.sh $* failed: $(cat "$stubs/out")"; }

# The installer's own `shellenv zsh` line counts as present; ~/.zshrc ends without a newline.
printf '%s\n' "eval \"\$(/opt/homebrew/bin/brew shellenv zsh)\"" >"$stubs/.zprofile"
printf 'alias ll="ls -l"' >"$stubs/.zshrc"

run
grep -q atuin "$stubs/.zshrc" && fail "base run wrote the Atuin line"
run --dev
run --dev

[[ "$(grep -c 'brew shellenv' "$stubs/.zprofile")" == 1 ]] || fail "brew shellenv not written exactly once in .zprofile: $(cat "$stubs/.zprofile")"
[[ "$(grep -c 'atuin init zsh' "$stubs/.zshrc")" == 1 ]] || fail "Atuin line not written exactly once: $(cat "$stubs/.zshrc")"
grep -qx 'alias ll="ls -l"' "$stubs/.zshrc" || fail "the last line of ~/.zshrc was joined: $(cat "$stubs/.zshrc")"
echo "ok: shell config"
