#!/bin/bash
# Checks what setup.sh changes in the shell setup: the lines in ~/.zprofile and ~/.zshrc, the
# starter .zshrc and the note on an existing one, the Oh My Zsh install and the permissions of
# Homebrew's zsh folders. brew, sudo, fdesetup, curl, uname
# and chmod are stubbed on PATH and Homebrew's prefix is a temp folder, so it runs on any machine.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
# The Oh My Zsh URL serves a fake installer: like the real one it creates $ZSH and, only when
# .zshrc is missing, writes a template; it logs one line per run. FAKE_OMZ_DOWNLOAD_FAILS makes
# that download fail. Any other URL serves a no-op.
cat >"${stubs}/curl" <<'STUB'
#!/bin/sh
case "$*" in
  *ohmyzsh*) [ -z "$FAKE_OMZ_DOWNLOAD_FAILS" ] || exit 22
  cat <<'INSTALLER'
mkdir "$ZSH" && touch "$ZSH/oh-my-zsh.sh"
rc="${ZDOTDIR:-$HOME}/.zshrc"
[ -e "$rc" ] || echo '# omz template' >"$rc"
echo "keep=$KEEP_ZSHRC chsh=$CHSH runzsh=$RUNZSH zsh=$ZSH" >>"$HOME/omz-runs"
INSTALLER
  ;;
  *) echo true ;;
esac
STUB
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
# chmod is real unless FAKE_CHMOD_FAILS is set.
cat >"${stubs}/chmod" <<'STUB'
#!/bin/sh
[ -z "$FAKE_CHMOD_FAILS" ] || exit 1
exec /bin/chmod "$@"
STUB
chmod +x "${stubs}"/*
prefix="${stubs}/homebrew"
mkdir -p "${prefix}/share/zsh/site-functions" "${prefix}/share/zsh-completions"
chmod -R g+w,o+w "${prefix}/share"

# Prints the message and, if given, the file that shows what went wrong.
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  [[ -z "${2:-}" ]] || cat "$2" >&2
  exit 1
}
# ZDOTDIR is cleared unless the case sets zdot, so a developer's own one is never written; ZSH too.
run() {
  MAC_SETUP_TEST_BREW_PREFIX="${prefix}" ZSH="" ZDOTDIR="${zdot:-}" HOME="${stubs}" PATH="${stubs}:${PATH}" "${repo}/setup.sh" "$@" >"${stubs}/out" 2>&1 ||
    fail "setup.sh $* failed:" "${stubs}/out"
}

# The installer's own `shellenv zsh` line counts as present; ~/.zshrc ends without a newline.
printf '%s\n' "eval \"\$(${prefix}/bin/brew shellenv zsh)\"" >"${stubs}/.zprofile"
printf 'alias ll="ls -l"' >"${stubs}/.zshrc"

# The starter .zshrc is valid zsh. zsh is on every Mac; CI's Linux job installs it.
command -v zsh >/dev/null || fail "zsh is needed to check zsh/starter.zshrc"
zsh -n "${repo}/zsh/starter.zshrc" || fail "zsh/starter.zshrc does not parse"

run
if grep -q atuin "${stubs}/.zshrc"; then fail "base run wrote the Atuin line" "${stubs}/.zshrc"; fi
[[ ! -e "${stubs}/omz-runs" ]] || fail "base run installed Oh My Zsh"
if grep -q '^Note:' "${stubs}/out"; then fail "base run printed a note on .zshrc:" "${stubs}/out"; fi
run --dev
# An existing .zshrc is kept; the run names every shell tool it does not load.
# Only the start and the end are checked, so adding a tool does not mean editing this line.
grep -q "^Note: ${stubs}/.zshrc does not load Oh My Zsh, zsh-completions, .*: ${repo}/zsh/starter.zshrc\$" "${stubs}/out" ||
  fail "no note naming the tools an existing .zshrc does not load, with the starter's path:" "${stubs}/out"
run --dev
runs="$(cat "${stubs}/omz-runs" || true)"
[[ "${runs}" == "keep=yes chsh=no runzsh=no zsh=${stubs}/.oh-my-zsh" ]] || fail "Oh My Zsh installer not run exactly once, unattended, keeping .zshrc:" "${stubs}/omz-runs"

n="$(grep -c 'brew shellenv' "${stubs}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "brew shellenv written ${n} times in .zprofile:" "${stubs}/.zprofile"
n="$(grep -c 'atuin init zsh' "${stubs}/.zshrc" || true)"
[[ "${n}" == 1 ]] || fail "Atuin line written ${n} times in .zshrc:" "${stubs}/.zshrc"
grep -qx 'alias ll="ls -l"' "${stubs}/.zshrc" || fail "the last line of .zshrc was joined:" "${stubs}/.zshrc"

# --dev removes group and other write from share and everything in share/zsh and share/zsh-completions.
writable="$(find "${prefix}/share" \( -perm -g=w -o -perm -o=w \))"
[[ -z "${writable}" ]] || fail "still group or other writable: ${writable}"

# When chmod fails, the run warns and goes on.
FAKE_CHMOD_FAILS=1 run --dev
grep -q 'Warning: could not remove group and other write' "${stubs}/out" || fail "no warning when chmod fails:" "${stubs}/out"
grep -q '^Done:' "${stubs}/out" || fail "the run stopped when chmod failed:" "${stubs}/out"

# A .zshrc from the dotfiles that already loads Atuin is left byte for byte as it was.
printf '%s\n' "eval \"\$(atuin init zsh)\"" >"${stubs}/dotfiles.zshrc"
cp "${stubs}/dotfiles.zshrc" "${stubs}/.zshrc"
run --dev
cmp -s "${stubs}/.zshrc" "${stubs}/dotfiles.zshrc" || fail "setup.sh changed a .zshrc that already loads Atuin:" "${stubs}/.zshrc"
grep -q '^Note: .* does not load Oh My Zsh,' "${stubs}/out" || fail "no note on an unchanged .zshrc that misses the tools:" "${stubs}/out"

# Any form that names a tool counts: Oh My Zsh's plugins=(), a plugin manager. fzf-tab is not fzf.
cat >"${stubs}/.zshrc" <<'ZSHRC'
plugins=(git fzf zoxide)
source $ZSH/oh-my-zsh.sh
zinit light Aloxaf/fzf-tab
ZSHRC
run --dev
grep -q 'does not load zsh-completions, starship, zsh-autosuggestions, zsh-syntax-highlighting\.' "${stubs}/out" ||
  fail "a tool named in another form counted as missing:" "${stubs}/out"
printf '%s\n' 'source /opt/homebrew/share/fzf-tab/fzf-tab.zsh' >"${stubs}/.zshrc"
run --dev
grep -q 'zsh-completions, fzf, zoxide,' "${stubs}/out" || fail "fzf-tab counted as fzf:" "${stubs}/out"

# A .zshrc that loads every tool gets no note; one that names them only in comments does.
cp "${repo}/zsh/starter.zshrc" "${stubs}/.zshrc"
run --dev
if grep -q '^Note:' "${stubs}/out"; then fail "note on a .zshrc that loads every tool:" "${stubs}/out"; fi
sed 's/^/# /' "${repo}/zsh/starter.zshrc" >"${stubs}/.zshrc"
run --dev
grep -q '^Note: .* does not load Oh My Zsh,' "${stubs}/out" || fail "commented lines counted as loading the tools:" "${stubs}/out"

# Something at the folder without oh-my-zsh.sh is skipped with a warning, not reinstalled.
mv "${stubs}/.oh-my-zsh" "${stubs}/omz.ok"
mkdir "${stubs}/.oh-my-zsh"
run --dev
grep -q 'has no oh-my-zsh.sh' "${stubs}/out" || fail "no warning for a folder without oh-my-zsh.sh:" "${stubs}/out"
n="$(grep -c . "${stubs}/omz-runs" || true)"
[[ "${n}" == 1 ]] || fail "the installer ran on an existing folder:" "${stubs}/omz-runs"
rmdir "${stubs}/.oh-my-zsh"
# So is a broken symlink.
ln -s "${stubs}/nowhere" "${stubs}/.oh-my-zsh"
run --dev
grep -q 'has no oh-my-zsh.sh' "${stubs}/out" || fail "no warning for a broken symlink:" "${stubs}/out"
rm "${stubs}/.oh-my-zsh"

# A failed Oh My Zsh download warns; the run goes on and still writes the Atuin line.
printf 'alias ll="ls -l"\n' >"${stubs}/.zshrc"
FAKE_OMZ_DOWNLOAD_FAILS=1 run --dev
grep -q 'Warning: Could not download the Oh My Zsh installer' "${stubs}/out" || fail "no warning when the Oh My Zsh download fails:" "${stubs}/out"
grep -q '^Done:' "${stubs}/out" || fail "the run stopped when the Oh My Zsh download failed:" "${stubs}/out"
grep -q 'atuin init zsh' "${stubs}/.zshrc" || fail "no Atuin line after a failed Oh My Zsh download:" "${stubs}/.zshrc"
mv "${stubs}/omz.ok" "${stubs}/.oh-my-zsh"

# With no .zshrc in ~, the starter is written there; a re-run leaves it as it is, with no note.
mv "${stubs}/.zshrc" "${stubs}/zshrc.saved"
run --dev
grep -q "^Wrote the starter .zshrc to ${stubs}/.zshrc" "${stubs}/out" || fail "no message about the starter .zshrc:" "${stubs}/out"
run --dev
cmp -s "${stubs}/.zshrc" "${repo}/zsh/starter.zshrc" || fail ".zshrc in HOME is not the starter .zshrc after two runs:" "${stubs}/.zshrc"
if grep -q '^Note:\|^Wrote the starter' "${stubs}/out"; then fail "a re-run wrote the starter again or noted it:" "${stubs}/out"; fi
mv "${stubs}/zshrc.saved" "${stubs}/.zshrc"

# With ZDOTDIR set and no .zshrc there, zsh reads its files from there: Oh My Zsh goes in
# $ZDOTDIR/ohmyzsh as the installer's default, and .zshrc is the starter, which the Oh My Zsh
# installer keeps and which already loads Atuin; no note. ~ stays as it was.
zdot="${stubs}/zdot"
mkdir "${zdot}"
cp "${stubs}/.zshrc" "${stubs}/zshrc.before"
run --dev
[[ -d "${zdot}/ohmyzsh" ]] || fail "ZDOTDIR run did not install Oh My Zsh in \$ZDOTDIR/ohmyzsh:" "${stubs}/omz-runs"
if grep -q '^Note:' "${stubs}/out"; then fail "note after writing the starter .zshrc:" "${stubs}/out"; fi
run --dev
cmp -s "${zdot}/.zshrc" "${repo}/zsh/starter.zshrc" || fail "ZDOTDIR .zshrc is not the starter .zshrc after two runs:" "${zdot}/.zshrc"
for f in .zprofile .zshrc; do
  n="$(grep -c 'brew shellenv\|atuin init zsh' "${zdot}/${f}" || true)"
  [[ "${n}" == 1 ]] || fail "ZDOTDIR ${f}:" "${zdot}/${f}"
done
cmp -s "${stubs}/.zshrc" "${stubs}/zshrc.before" || fail "a ZDOTDIR run changed ~/.zshrc:" "${stubs}/.zshrc"
echo "ok: shell config"
