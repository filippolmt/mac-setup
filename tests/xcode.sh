#!/bin/bash
# Checks the Xcode step of setup.sh --dev: mas get through sudo only when Xcode is missing, a
# warning and a final line naming Xcode, not a stop, when it is still missing afterwards.
# brew, sudo, mdfind, fdesetup, curl and uname are stubbed on PATH.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
printf '#!/bin/sh\necho true\n' >"${stubs}/curl"
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
# Spotlight finds Xcode only where FAKE_XCODE_ELSEWHERE is set.
cat >"${stubs}/mdfind" <<'STUB'
#!/bin/sh
[ -z "$FAKE_XCODE_ELSEWHERE" ] || echo "$HOME/Applications/Xcode-beta.app"
STUB
# Logs every mas call. FAKE_MAS: installs puts Xcode.app in place, fails exits 1, silent exits 0
# without installing. Other sudo calls succeed.
cat >"${stubs}/sudo" <<'STUB'
#!/bin/sh
case "$1" in
  */mas) echo "$*" >>"$HOME/mas-calls"
    case "$FAKE_MAS" in
      installs) mkdir "$MAC_SETUP_TEST_APPLICATIONS/Xcode.app" ;;
      fails) exit 1 ;;
    esac ;;
esac
exit 0
STUB
chmod +x "${stubs}"/*

fail() { printf 'FAIL (%s): %s\n' "$1" "$2" >&2; exit 1; }

# Usage: run NAME XCODE(missing|present|elsewhere) FAKE_MAS [setup.sh args]. Sets out and calls.
run() {
  local name="$1" xcode="$2" mas="$3" home="${stubs}/home-$1" elsewhere=""
  shift 3
  mkdir -p "${home}/Applications"
  [[ "${xcode}" == present ]] && mkdir "${home}/Applications/Xcode.app"
  [[ "${xcode}" == elsewhere ]] && elsewhere=1
  out="${home}/out"
  FAKE_MAS="${mas}" FAKE_XCODE_ELSEWHERE="${elsewhere}" MAC_SETUP_TEST_APPLICATIONS="${home}/Applications" \
    MAC_SETUP_TEST_BREW_PREFIX="${stubs}/homebrew" ZSH="" ZDOTDIR="" HOME="${home}" PATH="${stubs}:${PATH}" \
    "${repo}/setup.sh" "$@" >"${out}" 2>&1 || { cat "${out}" >&2; fail "${name}" "setup failed (output above)"; }
  calls="$(cat "${home}/mas-calls" 2>/dev/null || true)"
}

no_calls() { [[ -z "${calls}" ]] || fail "$1" "mas called: ${calls}"; }
all_done() { grep -q '^Done: every app is installed (lists' "${out}" || fail "$1" "no plain Done line"; }
xcode_warned() {
  grep -qF "Warning: Xcode is not installed" "${out}" || fail "$1" "no warning"
  grep -q '^Done: every app is installed except Xcode' "${out}" || fail "$1" "final line does not name Xcode"
}

run installs missing installs --dev
[[ "${calls}" == "${stubs}/homebrew/bin/mas get 497799835" ]] || fail installs "not one mas get of Xcode: ${calls}"
if grep -q "Warning: Xcode" "${out}"; then fail installs "unexpected warning"; fi
all_done installs
echo "ok: Xcode missing, mas installs it"

run fails missing fails --dev
xcode_warned fails
echo "ok: mas fails"

run silent missing silent --dev
xcode_warned silent
echo "ok: mas exits 0 but Xcode is still missing"

run present present installs --dev
no_calls present
all_done present
echo "ok: Xcode in Applications"

run elsewhere elsewhere installs --dev
no_calls elsewhere
echo "ok: Xcode found by Spotlight under another name"

run base missing installs
no_calls base
all_done base
echo "ok: no Xcode without --dev"
