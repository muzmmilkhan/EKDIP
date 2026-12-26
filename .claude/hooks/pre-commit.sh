#!/usr/bin/env bash
# PreToolUse(Bash) hook: runs checks before `git commit`.
# Fails open when tooling is missing. Exit 2 blocks the commit; stderr goes back to Claude.
# POSIX features only (works with macOS bash 3.2).

payload=$(cat)

case "$payload" in
  *"git commit"*) ;;
  *) exit 0 ;;
esac

# The project has no git repo or code yet; skip quietly until it does.
if ! command -v git >/dev/null 2>&1 || ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "pre-commit hook: not a git repo, skipping checks" >&2
  exit 0
fi

root=$(git rev-parse --show-toplevel) || exit 0
cd "$root" || exit 0

staged=$(git diff --cached --name-only --diff-filter=ACMR)
[ -z "$staged" ] && exit 0

fail=""
run() {
  # run <label> <command...>
  label=$1; shift
  if ! "$@" >/tmp/ekdip-precommit.$$ 2>&1; then
    fail="$fail
[$label] failed: $(tail -n 15 /tmp/ekdip-precommit.$$)"
  fi
  rm -f /tmp/ekdip-precommit.$$
}
have() { command -v "$1" >/dev/null 2>&1; }
note() { echo "pre-commit hook: $1" >&2; }

py_files=$(printf '%s\n' "$staged" | grep -E '\.py$' || true)
web_changed=$(printf '%s\n' "$staged" | grep -E '^apps/web/' || true)
tf_changed=$(printf '%s\n' "$staged" | grep -E '^infra/terraform/.*\.tf$' || true)

# 1. Type checks
# <TODO: confirm commands once pyproject.toml / apps/web/package.json exist>
if [ -n "$py_files" ] && [ -f pyproject.toml ]; then
  if have mypy; then run mypy mypy $py_files; else note "mypy missing, skipped"; fi
fi
if [ -n "$web_changed" ] && [ -f apps/web/package.json ]; then
  if have pnpm; then run web-typecheck pnpm -C apps/web run --if-present typecheck; else note "pnpm missing, skipped"; fi
fi

# 2. Lint on staged files
if [ -n "$py_files" ] && [ -f pyproject.toml ]; then
  if have ruff; then run ruff ruff check $py_files; else note "ruff missing, skipped"; fi
fi
if [ -n "$web_changed" ] && [ -f apps/web/package.json ] && have pnpm; then
  run web-lint pnpm -C apps/web run --if-present lint
fi
if [ -n "$tf_changed" ]; then
  if have terraform; then run terraform-fmt terraform fmt -check -recursive infra/terraform; else note "terraform missing, skipped"; fi
fi

# 3. Tests (scoped to changed areas)
if [ -n "$py_files" ] && [ -f pyproject.toml ]; then
  if have pytest; then run pytest pytest -q; else note "pytest missing, skipped"; fi
fi
if [ -n "$web_changed" ] && [ -f apps/web/package.json ] && have pnpm; then
  run web-test pnpm -C apps/web run --if-present test
fi

if [ -n "$fail" ]; then
  echo "pre-commit checks failed; fix before committing:$fail" >&2
  exit 2
fi
exit 0
