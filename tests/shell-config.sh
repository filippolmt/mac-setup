#!/bin/bash
# Checks that setup.sh adds the Homebrew line to .zprofile once and leaves .zshrc alone, with brew, sudo and fdesetup stubbed on PATH.
set -euo pipefail

if [[ -e /opt/homebrew/bin/brew ]]; then
  echo "tests/shell-config.sh is meant for Linux/CI: /opt/homebrew/bin/brew exists, so setup.sh would run the real Homebrew." >&2
  exit 1
fi

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
printf '#!/bin/sh\necho true\n' >"${stubs}/curl"
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
chmod +x "${stubs}"/*

# Prints the message and, if given, the file that shows what went wrong.
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  [[ -z "${2:-}" ]] || cat "$2" >&2
  exit 1
}
# ZDOTDIR is cleared unless the case sets zdot, so a developer's own one is never written.
run() {
  ZDOTDIR="${zdot:-}" HOME="${stubs}" PATH="${stubs}:${PATH}" "${repo}/setup.sh" "$@" >"${stubs}/out" 2>&1 ||
    fail "setup.sh $* failed:" "${stubs}/out"
}

# The installer's own `shellenv zsh` line counts as present.
printf '%s\n' "eval \"\$(/opt/homebrew/bin/brew shellenv zsh)\"" >"${stubs}/.zprofile"
printf 'alias ll="ls -l"\n' >"${stubs}/.zshrc"
cp "${stubs}/.zshrc" "${stubs}/zshrc.before"
run
run --dev
n="$(grep -c 'brew shellenv' "${stubs}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "brew shellenv written ${n} times in .zprofile:" "${stubs}/.zprofile"
# .zshrc belongs to the user's dotfiles (chezmoi): any write there is drift.
cmp -s "${stubs}/.zshrc" "${stubs}/zshrc.before" || fail "setup.sh changed .zshrc:" "${stubs}/.zshrc"

# A .zprofile without a trailing newline: the line goes on its own line.
printf 'export EDITOR=vi' >"${stubs}/.zprofile"
run --dev
grep -qx 'export EDITOR=vi' "${stubs}/.zprofile" || fail "the last line of .zprofile was joined:" "${stubs}/.zprofile"
n="$(grep -c 'brew shellenv' "${stubs}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "brew shellenv written ${n} times in .zprofile:" "${stubs}/.zprofile"

# With ZDOTDIR set, zsh reads .zprofile from there: the line goes there, ~ stays as it was.
zdot="${stubs}/zdot"
mkdir "${zdot}"
cp "${stubs}/.zprofile" "${stubs}/zprofile.before"
run --dev
n="$(grep -c 'brew shellenv' "${zdot}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "ZDOTDIR .zprofile:" "${zdot}/.zprofile"
cmp -s "${stubs}/.zprofile" "${stubs}/zprofile.before" || fail "a ZDOTDIR run changed ~/.zprofile:" "${stubs}/.zprofile"
echo "ok: shell config"
