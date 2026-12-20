#!/bin/bash
# Checks what setup.sh changes in the shell setup: ZDOTDIR, the lines in ~/.zprofile and ~/.zshrc, the
# starter .zshrc and the note on an existing one, the Oh My Zsh install and the permissions of
# Homebrew's zsh folders. brew, sudo, fdesetup, curl, uname
# and chmod are stubbed on PATH and Homebrew's prefix is a temp folder, so it runs on any machine.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
# curl stub. The Oh My Zsh URL serves a fake installer: like the real one it creates $ZSH and,
# only when .zshrc is missing, writes its template; it logs one line per run. A URL of this
# repository (a piped run) copies the file from the clone in FAKE_REPO to curl's -o path.
# FAKE_OMZ_DOWNLOAD_FAILS and FAKE_STARTER_DOWNLOAD_FAILS make those downloads fail. Any other
# URL serves a no-op.
cat >"${stubs}/curl" <<'STUB'
#!/bin/sh
out="" url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
case "$url" in
  *ohmyzsh*) [ -z "$FAKE_OMZ_DOWNLOAD_FAILS" ] || exit 22
  cat <<'INSTALLER'
mkdir "$ZSH" && touch "$ZSH/oh-my-zsh.sh"
rc="${ZDOTDIR:-$HOME}/.zshrc"
[ -e "$rc" ] || echo '# omz template' >"$rc"
echo "keep=$KEEP_ZSHRC chsh=$CHSH runzsh=$RUNZSH zsh=$ZSH" >>"$HOME/omz-runs"
INSTALLER
  ;;
  */filippolmt/mac-setup/*)
    case "$url" in *starter.zshrc) [ -z "$FAKE_STARTER_DOWNLOAD_FAILS" ] || exit 22 ;; esac
    path="${url#*/filippolmt/mac-setup/}"
    cp "$FAKE_REPO/${path#*/}" "$out" ;;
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
mkdir -p "${prefix}/share/zsh/site-functions" "${prefix}/share/zsh-completions" "${prefix}/bin"
# toolbox stub in the test prefix: logs each call. `bridge status` reports the bridge installed
# when FAKE_BRIDGE_INSTALLED is set; FAKE_TOOLBOX_FAILS makes any other call fail.
cat >"${prefix}/bin/toolbox" <<'STUB'
#!/bin/sh
echo "$*" >>"$HOME/toolbox-runs"
case "$*" in
  "bridge status") echo "agent installed: ${FAKE_BRIDGE_INSTALLED:-false}" ;;
  *) [ -z "$FAKE_TOOLBOX_FAILS" ] ;;
esac
STUB
chmod +x "${prefix}/bin/toolbox"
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
# zsh, reading the starter .zshrc from ZDOTDIR $1 (empty: HOME), must use the Oh My Zsh folder $2 that
# setup.sh installed: the folder rule is written in both. Only Homebrew's test prefix and the
# system's own commands, so none of the developer's tools load.
starter_uses_omz_folder() {
  local used
  used="$(env -i HOME="${stubs}" ZDOTDIR="$1" HOMEBREW_PREFIX="${prefix}" PATH=/usr/bin:/bin \
    zsh -f -c 'source "${ZDOTDIR:-$HOME}/.zshrc"; print -r -- "$ZSH"' 2>&1 | tail -n 1 || true)"
  [[ "${used}" == "$2" ]] || fail "the starter .zshrc uses Oh My Zsh in '${used}', setup.sh installed it in '$2'"
}
# As run, but piped into bash as the README's curl command does: files come from the curl stub.
run_piped() {
  MAC_SETUP_REF=test-ref FAKE_REPO="${repo}" MAC_SETUP_TEST_BREW_PREFIX="${prefix}" ZSH="" ZDOTDIR="${zdot:-}" HOME="${stubs}" PATH="${stubs}:${PATH}" \
    /bin/bash -s -- "$@" <"${repo}/setup.sh" >"${stubs}/out" 2>&1 || fail "piped setup.sh $* failed:" "${stubs}/out"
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
[[ ! -e "${stubs}/toolbox-runs" ]] || fail "base run called toolbox:" "${stubs}/toolbox-runs"
run --dev
# The bridge is not installed: --dev only asks, toolbox keeps it opt-in.
runs="$(cat "${stubs}/toolbox-runs" || true)"
[[ "${runs}" == "bridge status" ]] || fail "--dev did more than check a bridge that is not installed:" "${stubs}/toolbox-runs"
# An existing .zshrc is kept; the run names every shell tool it does not mention.
# Only the start and the end are checked, so adding a tool does not mean editing this line.
grep -q "^Note: ${stubs}/.zshrc does not mention Oh My Zsh, zsh-completions, .*: ${repo}/zsh/starter.zshrc\$" "${stubs}/out" ||
  fail "no note naming the tools an existing .zshrc does not mention, with the starter's path:" "${stubs}/out"
# Piped, the note points to the starter's URL at MAC_SETUP_REF instead.
run_piped --dev
grep -q "^Note: .*: https://raw.githubusercontent.com/filippolmt/mac-setup/test-ref/zsh/starter.zshrc\$" "${stubs}/out" ||
  fail "piped, the note does not point to the starter's URL:" "${stubs}/out"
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

# An installed bridge is reinstalled once per run.
rm "${stubs}/toolbox-runs"
FAKE_BRIDGE_INSTALLED=true run --dev
runs="$(cat "${stubs}/toolbox-runs")"
[[ "${runs}" == "bridge status"$'\n'"bridge install" ]] || fail "--dev did not reinstall an installed bridge exactly once:" "${stubs}/toolbox-runs"
# When toolbox bridge install fails, the run warns and goes on.
FAKE_BRIDGE_INSTALLED=true FAKE_TOOLBOX_FAILS=1 run --dev
grep -q '^Warning: toolbox bridge install failed' "${stubs}/out" || fail "no warning when toolbox bridge install fails:" "${stubs}/out"
grep -q '^Done:' "${stubs}/out" || fail "the run stopped when toolbox bridge install failed:" "${stubs}/out"

# When chmod fails, the run warns and goes on.
FAKE_CHMOD_FAILS=1 run --dev
grep -q 'Warning: could not remove group and other write' "${stubs}/out" || fail "no warning when chmod fails:" "${stubs}/out"
grep -q '^Done:' "${stubs}/out" || fail "the run stopped when chmod failed:" "${stubs}/out"

# A .zshrc from the dotfiles that already loads Atuin is left byte for byte as it was.
printf '%s\n' "eval \"\$(atuin init zsh)\"" >"${stubs}/dotfiles.zshrc"
cp "${stubs}/dotfiles.zshrc" "${stubs}/.zshrc"
run --dev
cmp -s "${stubs}/.zshrc" "${stubs}/dotfiles.zshrc" || fail "setup.sh changed a .zshrc that already loads Atuin:" "${stubs}/.zshrc"
grep -q '^Note: .* does not mention Oh My Zsh,' "${stubs}/out" || fail "no note on an unchanged .zshrc that misses the tools:" "${stubs}/out"

# Any form that names a tool counts: Oh My Zsh's plugins=(), a plugin manager. fzf-tab is not fzf.
cat >"${stubs}/.zshrc" <<'ZSHRC'
plugins=(git fzf zoxide)
source $ZSH/oh-my-zsh.sh
zinit light Aloxaf/fzf-tab
ZSHRC
run --dev
grep -q 'does not mention zsh-completions, starship, zsh-autosuggestions, zsh-syntax-highlighting\.' "${stubs}/out" ||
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
grep -q '^Note: .* does not mention Oh My Zsh,' "${stubs}/out" || fail "commented lines counted as loading the tools:" "${stubs}/out"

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
starter_uses_omz_folder "" "${stubs}/.oh-my-zsh"
n="$(grep -c 'atuin init zsh' "${stubs}/.zshrc" || true)"
[[ "${n}" == 1 ]] || fail "Atuin line ${n} times in the starter .zshrc after two runs:" "${stubs}/.zshrc"
if grep -q '^Note:\|^Wrote the starter' "${stubs}/out"; then fail "a re-run wrote the starter again or noted it:" "${stubs}/out"; fi
# If the starter cannot be downloaded, the run warns and goes on: the Oh My Zsh template instead.
rm "${stubs}/.zshrc"
mv "${stubs}/.oh-my-zsh" "${stubs}/omz.ok"
FAKE_STARTER_DOWNLOAD_FAILS=1 run_piped --dev
grep -q '^Warning: Could not download the starter .zshrc' "${stubs}/out" || fail "no warning when the starter download fails:" "${stubs}/out"
grep -q '^Done:' "${stubs}/out" || fail "the run stopped when the starter download failed:" "${stubs}/out"
first="$(head -n 1 "${stubs}/.zshrc" || true)"
[[ "${first}" == "# omz template" ]] || fail "without the starter, .zshrc is not the Oh My Zsh template:" "${stubs}/.zshrc"
rm -rf "${stubs}/.oh-my-zsh"
mv "${stubs}/omz.ok" "${stubs}/.oh-my-zsh"

# A .zshrc symlink to a missing file is left alone, its target not created, with a warning.
rm "${stubs}/.zshrc"
ln -s "${stubs}/dotfiles/zshrc" "${stubs}/.zshrc"
run --dev
[[ -L "${stubs}/.zshrc" && ! -e "${stubs}/dotfiles/zshrc" ]] || fail "setup.sh wrote through a broken .zshrc symlink"
grep -q 'is a symlink to a missing file' "${stubs}/out" || fail "no warning for a broken .zshrc symlink:" "${stubs}/out"
if grep -q '^Note:' "${stubs}/out"; then fail "note on a broken .zshrc symlink:" "${stubs}/out"; fi
rm "${stubs}/.zshrc"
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
starter_uses_omz_folder "${zdot}" "${zdot}/ohmyzsh"
for f in .zprofile .zshrc; do
  n="$(grep -c 'brew shellenv\|atuin init zsh' "${zdot}/${f}" || true)"
  [[ "${n}" == 1 ]] || fail "ZDOTDIR ${f}:" "${zdot}/${f}"
done
cmp -s "${stubs}/.zshrc" "${stubs}/zshrc.before" || fail "a ZDOTDIR run changed ~/.zshrc:" "${stubs}/.zshrc"
# A ZDOTDIR that does not exist yet is created, and gets the starter .zshrc and the Homebrew line;
# a re-run creates nothing and adds nothing.
zdot="${stubs}/not-yet/zdot"
run --dev
grep -q "^Created ZDOTDIR ${zdot}" "${stubs}/out" || fail "no message about creating ZDOTDIR:" "${stubs}/out"
run --dev
if grep -q '^Created ZDOTDIR' "${stubs}/out"; then fail "a re-run created ZDOTDIR again:" "${stubs}/out"; fi
cmp -s "${zdot}/.zshrc" "${repo}/zsh/starter.zshrc" || fail "the new ZDOTDIR did not get the starter .zshrc:" "${zdot}/.zshrc"
n="$(grep -c 'brew shellenv' "${zdot}/.zprofile" || true)"
[[ "${n}" == 1 ]] || fail "brew shellenv ${n} times in the new ZDOTDIR's .zprofile:" "${zdot}/.zprofile"

# Without --dev too: the folder is created for .zprofile, and gets no .zshrc.
zdot="${stubs}/not-yet/base"
run
[[ -f "${zdot}/.zprofile" && ! -e "${zdot}/.zshrc" ]] || fail "a base run with a missing ZDOTDIR:" "${stubs}/out"

# A ZDOTDIR that is relative, a file, or a symlink to a missing folder stops the run before any
# install, with what to fix, and nothing is created.
run_fails() {
  if MAC_SETUP_TEST_BREW_PREFIX="${prefix}" ZSH="" ZDOTDIR="$1" HOME="${stubs}" PATH="${stubs}:${PATH}" \
    "${repo}/setup.sh" --dev >"${stubs}/out" 2>&1; then fail "setup.sh succeeded with ZDOTDIR=$1:" "${stubs}/out"; fi
  grep -q "^Error: $2" "${stubs}/out" || fail "with ZDOTDIR=$1, no error '$2':" "${stubs}/out"
  if grep -q '^Installing the apps' "${stubs}/out"; then fail "with ZDOTDIR=$1, apps were installed first:" "${stubs}/out"; fi
}
(cd "${stubs}" && run_fails rel/zdot "ZDOTDIR is 'rel/zdot', not a full path")
[[ ! -e "${stubs}/rel" ]] || fail "a relative ZDOTDIR was created"
touch "${stubs}/zdot-file"
run_fails "${stubs}/zdot-file" "ZDOTDIR ${stubs}/zdot-file is a file"
ln -s "${stubs}/dotfiles-zsh" "${stubs}/zdot-link"
run_fails "${stubs}/zdot-link" "ZDOTDIR ${stubs}/zdot-link is a symlink to a missing folder"
[[ ! -e "${stubs}/dotfiles-zsh" ]] || fail "the target of a broken ZDOTDIR symlink was created"
echo "ok: shell config"
