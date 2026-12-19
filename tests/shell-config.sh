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
for cmd in brew sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
# The Oh My Zsh URL serves an installer that creates $ZSH and logs one line per run; any other URL a no-op.
cat >"${stubs}/curl" <<'STUB'
#!/bin/sh
case "$*" in
  *ohmyzsh*) echo 'mkdir "$ZSH" && echo "keep=$KEEP_ZSHRC chsh=$CHSH runzsh=$RUNZSH" >>"$HOME/omz-runs"' ;;
  *) echo true ;;
esac
STUB
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
chmod +x "${stubs}"/*

# Prints the message and, if given, the file that shows what went wrong.
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  [[ -z "${2:-}" ]] || cat "$2" >&2
  exit 1
}
# ZDOTDIR is cleared unless the case sets zdot, so a developer's own one is never written; ZSH too.
run() {
  ZSH="" ZDOTDIR="${zdot:-}" HOME="${stubs}" PATH="${stubs}:${PATH}" "${repo}/setup.sh" "$@" >"${stubs}/out" 2>&1 ||
    fail "setup.sh $* failed:" "${stubs}/out"
}

# The installer's own `shellenv zsh` line counts as present; ~/.zshrc ends without a newline.
printf '%s\n' "eval \"\$(/opt/homebrew/bin/brew shellenv zsh)\"" >"${stubs}/.zprofile"
printf 'alias ll="ls -l"' >"${stubs}/.zshrc"

run
if grep -q atuin "${stubs}/.zshrc"; then fail "base run wrote the Atuin line" "${stubs}/.zshrc"; fi
[[ ! -e "${stubs}/omz-runs" ]] || fail "base run installed Oh My Zsh"
run --dev
run --dev
runs="$(cat "${stubs}/omz-runs" || true)"
[[ "${runs}" == "keep=yes chsh=no runzsh=no" ]] || fail "Oh My Zsh installer not run exactly once, unattended, keeping .zshrc:" "${stubs}/omz-runs"

n="$(grep -c 'brew shellenv' "${stubs}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "brew shellenv written ${n} times in .zprofile:" "${stubs}/.zprofile"
n="$(grep -c 'atuin init zsh' "${stubs}/.zshrc" || true)"
[[ "${n}" == 1 ]] || fail "Atuin line written ${n} times in .zshrc:" "${stubs}/.zshrc"
grep -qx 'alias ll="ls -l"' "${stubs}/.zshrc" || fail "the last line of .zshrc was joined:" "${stubs}/.zshrc"

# A .zshrc from the dotfiles that already loads Atuin is left byte for byte as it was.
printf '%s\n' "eval \"\$(atuin init zsh)\"" >"${stubs}/dotfiles.zshrc"
cp "${stubs}/dotfiles.zshrc" "${stubs}/.zshrc"
run --dev
cmp -s "${stubs}/.zshrc" "${stubs}/dotfiles.zshrc" || fail "setup.sh changed a .zshrc that already loads Atuin:" "${stubs}/.zshrc"

# With ZDOTDIR set, zsh reads its files from there: the lines go there, ~ stays as it was.
zdot="${stubs}/zdot"
mkdir "${zdot}"
cp "${stubs}/.zshrc" "${stubs}/zshrc.before"
run --dev
for f in .zprofile .zshrc; do
  n="$(grep -c 'brew shellenv\|atuin init zsh' "${zdot}/${f}" || true)"
  [[ "${n}" == 1 ]] || fail "ZDOTDIR ${f}:" "${zdot}/${f}"
done
cmp -s "${stubs}/.zshrc" "${stubs}/zshrc.before" || fail "a ZDOTDIR run changed ~/.zshrc:" "${stubs}/.zshrc"
echo "ok: shell config"
