# mac-setup

Public repository: files, issues, pull requests and commit messages must never
contain organization or client names, internal hostnames, IPs or credentials.
Anything organization-specific belongs in a separate private repository that
calls this one.

## Gotchas

`setup.sh` runs under macOS `/bin/bash` 3.2 on a fresh Mac: no bash 4+ features
(`inherit_errexit`, `declare -A`, `${var,,}`, `mapfile`). Review rules live in
`CODING_STANDARDS.md`.

## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues for `filippolmt/mac-setup`, via `gh`. See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root, created lazily. See `docs/agents/domain.md`.
