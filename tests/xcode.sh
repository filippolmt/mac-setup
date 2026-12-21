#!/bin/bash
# Checks the Xcode step of setup.sh --dev: mas get through sudo only when Xcode is missing,
# and a warning, not a stop, when it fails. brew, sudo, fdesetup, curl and uname are stubbed on PATH.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
printf '#!/bin/sh\necho true\n' >"${stubs}/curl"
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
# Logs every mas call and fails it when FAKE_MAS_FAILS is set; other sudo calls succeed.
cat >"${stubs}/sudo" <<'STUB'
#!/bin/sh
case "$1" in
  */mas) echo "$*" >>"$HOME/mas-calls"; [ -z "$FAKE_MAS_FAILS" ] ;;
  *) exit 0 ;;
esac
STUB
chmod +x "${stubs}"/*

fail() { printf 'FAIL (%s): %s\n' "$1" "$2" >&2; exit 1; }

run() {
  local name="$1" home="${stubs}/home-$1"
  mkdir -p "${home}/Applications"
  [[ "$2" == present ]] && mkdir "${home}/Applications/Xcode.app"
  out="${home}/out"
  FAKE_MAS_FAILS="$3" MAC_SETUP_TEST_APPLICATIONS="${home}/Applications" MAC_SETUP_TEST_BREW_PREFIX="${stubs}/homebrew" \
    ZSH="" ZDOTDIR="" HOME="${home}" PATH="${stubs}:${PATH}" "${repo}/setup.sh" --dev >"${out}" 2>&1 ||
    { cat "${out}" >&2; fail "${name}" "setup failed (output above)"; }
  calls="$(cat "${home}/mas-calls" 2>/dev/null || true)"
}

run missing missing ""
[[ "${calls}" == */mas\ get\ 497799835 ]] || fail missing "no mas get of Xcode: ${calls}"
if grep -q "Xcode did not install" "${out}"; then fail missing "unexpected warning"; fi
echo "ok: Xcode missing"

run failing missing 1
grep -qF "Warning: Xcode did not install" "${out}" || fail failing "no warning"
echo "ok: Xcode install fails"

run present present ""
[[ -z "${calls}" ]] || fail present "mas called with Xcode installed: ${calls}"
echo "ok: Xcode present"
