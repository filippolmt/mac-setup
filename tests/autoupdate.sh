#!/bin/bash
# Checks that setup.sh --dev starts brew autoupdate only when it was never configured, and that a
# failed start warns without stopping the run. brew, sudo, fdesetup, curl and uname are stubbed on PATH.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
for cmd in sudo fdesetup; do printf '#!/bin/sh\nexit 0\n' >"${stubs}/${cmd}"; done
printf '#!/bin/sh\necho true\n' >"${stubs}/curl"
printf '#!/bin/sh\necho arm64\n' >"${stubs}/uname"
# Logs every `brew autoupdate` call. status prints FAKE_STATUS; start exits FAKE_START_RC.
cat >"${stubs}/brew" <<'STUB'
#!/bin/sh
[ "$1" = autoupdate ] || exit 0
echo "$*" >>"$HOME/autoupdate-calls"
case "$2" in
  status) echo "$FAKE_STATUS" ;;
  start) exit "${FAKE_START_RC:-0}" ;;
esac
STUB
chmod +x "${stubs}"/*

fail() { printf 'FAIL (%s): %s\n' "$1" "$2" >&2; exit 1; }

# Usage: run NAME STATUS START_RC [setup.sh args]. Sets out and calls.
run() {
  local name="$1" home="${stubs}/home-$1"
  mkdir -p "${home}"
  out="${home}/out"
  FAKE_STATUS="$2" FAKE_START_RC="$3" MAC_SETUP_TEST_BREW_PREFIX="${stubs}/homebrew" \
    ZSH="" ZDOTDIR="" HOME="${home}" PATH="${stubs}:${PATH}" \
    "${repo}/setup.sh" "${@:4}" >"${out}" 2>&1 || { cat "${out}" >&2; fail "${name}" "setup failed (output above)"; }
  calls="$(cat "${home}/autoupdate-calls" 2>/dev/null || true)"
}

not_configured="Autoupdate is not configured. Use \`brew autoupdate start\` to begin."
expected="autoupdate status
autoupdate start 1d --upgrade --cleanup --sudo"

run fresh "${not_configured}" 0 --dev
[[ "${calls}" == "${expected}" ]] || fail fresh "unexpected calls: ${calls}"
if grep -q "Warning: brew autoupdate" "${out}"; then fail fresh "unexpected warning"; fi
echo "ok: never configured, started"

for state in running stopped; do
  run "${state}" "Autoupdate is installed and ${state}." 0 --dev
  [[ "${calls}" == "autoupdate status" ]] || fail "${state}" "started again: ${calls}"
  echo "ok: ${state}, left alone"
done

run failing "${not_configured}" 1 --dev
grep -qF "Warning: brew autoupdate start failed" "${out}" || fail failing "no warning"
grep -q '^Done:' "${out}" || fail failing "the run stopped"
echo "ok: a failed start warns and goes on"

run base "${not_configured}" 0
[[ -z "${calls}" ]] || fail base "called without --dev: ${calls}"
echo "ok: nothing without --dev"
