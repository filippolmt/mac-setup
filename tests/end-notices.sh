#!/bin/bash
# Checks the end-of-run notices for every `fdesetup isactive` result by running setup.sh
# with brew, sudo and fdesetup stubbed on PATH. CI covers only the runner's real FileVault state.
set -euo pipefail

# setup.sh calls /opt/homebrew/bin/brew by absolute path, so the brew stub cannot shadow a real one.
if [[ -e /opt/homebrew/bin/brew ]]; then
  echo "tests/end-notices.sh is meant for Linux/CI: /opt/homebrew/bin/brew exists, so setup.sh would run the real Homebrew." >&2
  exit 1
fi

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in brew sudo; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
# Without /opt/homebrew/bin/brew, setup.sh downloads and runs the Homebrew installer: serve a no-op one.
printf '#!/bin/sh\necho true\n' >"${stubs}/curl"
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
cat >"${stubs}/fdesetup" <<'STUB'
#!/bin/sh
exit "$FAKE_FDESETUP_RC"
STUB
chmod +x "${stubs}"/*

fail() { printf 'FAIL (fdesetup exit %s): %s\n' "$1" "$2" >&2; exit 1; }

for rc in 0 1 2 12; do
  out="${stubs}/out-${rc}"
  FAKE_FDESETUP_RC=${rc} ZDOTDIR="" HOME="${stubs}" PATH="${stubs}:${PATH}" "${repo}/setup.sh" >"${out}" 2>&1 || { cat "${out}" >&2; fail "${rc}" "setup failed (output above)"; }
  grep -qF "NetBird is installed but not connected" "${out}" || fail "${rc}" "no NetBird reminder"
  case ${rc} in
    1) grep -qF "FileVault is off" "${out}" || fail "${rc}" "no FileVault warning"
       grep -qF "System Settings > Privacy & Security > FileVault" "${out}" || fail "${rc}" "no instructions to turn FileVault on" ;;
    0 | 2) if grep -qi "FileVault" "${out}"; then fail "${rc}" "unexpected FileVault output"; fi ;;
    *) grep -qF "Could not check FileVault" "${out}" || fail "${rc}" "no soft note" ;;
  esac
  echo "ok: fdesetup exit ${rc}"
done
