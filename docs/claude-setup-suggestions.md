# Claude Code setup: suggestions and open decisions

Date: 2026-12-26 · Claude Code 2.1.356 (Apple Claude Code 1.17.1) · first-party API through the Apple gateway (`apiKeyHelper`) · macOS, bash 3.2

## 1. Protected files found
None at setup time. A root `CLAUDE.md` (33 lines) was created by the setup. It matches the protected pattern, so from now on it is protected: propose changes to it here instead of editing it. No `SKILLS.md` exists.

## 2. Suggested changes to `CLAUDE.md`
- Replace the `<TODO: ...>` commands in **Commands** once `pyproject.toml`, `apps/web/package.json` and `infra/terraform` exist (Phase 1 of `docs/05-Delivery-Phases.md`). Make these changes between sessions.
- When the monorepo exists, list each package's commands briefly in CLAUDE.md and move package-specific conventions into `.claude/rules/<package>.md` with `paths:`.
- Keep it under 150 lines.

## 3. `SKILLS.md`
None found. Claude Code loads `.claude/skills/<name>/SKILL.md`, not `SKILLS.md`; don't create one.

## 4. Per-run budgets (tool calls per run, guidance only)
Going over a budget is a signal to split the task, not a failure. The repo is small today, so these are the starting values.

| Agent | Tier | Budget | `maxTurns` set |
|---|---|---|---|
| Explore | haiku | 10 | 30 |
| log-triage | haiku | 10 | 15 |
| opus-consultant | opus | 10 | 10 |
| code-reviewer | sonnet | 30 | 60 |
| planner | opus | 40 | 40 |
| architect | opus | 40 | 40 |
| implementer | sonnet | 120 | 120 |
| test-engineer | sonnet | 80 | not created |

## 5. Skipped agents and skills

| Item | Reason | Add when |
|---|---|---|
| `test-engineer` agent, `/test` skill, `.claude/rules/tests.md` | No test command exists (docs only) | The first test command lands (planned `pytest`, web tests; Phase 1–2) |
| `/wait` skill | No long-running jobs yet | Builds, `terraform plan/apply` or test suites take several minutes |
| `/fix-issue` skill | No issue tracker referenced for this project (Jira in the docs is a data source, not the team's tracker) | The team picks a tracker and it's reachable by CLI |
| Package/language rules (python, web, terraform, migrations) | No linters, configs or code to take conventions from | Each package gets its config (ruff/mypy, eslint/tsconfig, tflint) |
| `.claude/rules/cost-and-delegation.md` | Only needed when a protected root CLAUDE.md already existed; the created CLAUDE.md contains that section | — |
| Usage report script | Not requested; `scripts/claude_usage/README.md` describes it and `/cost-report` has a working jq fallback | When you want dollar figures and daily trends |

`/pr-review` was created because `gh` is installed and authenticated, but it needs a git repo with a remote.

## 6. Open decisions and placeholders

| Placeholder | Where | What's needed |
|---|---|---|
| `<DECIDE: probe result>` 1-hour cache TTL | not set in `settings.json` (on purpose) | See §7 |
| `<TODO: commands>` | `CLAUDE.md` Commands, `.claude/hooks/pre-commit.sh`, `permissions.allow` | The real lint/type/test/fmt commands once manifests exist; then add them to `permissions.allow` |
| Git remote | — | The repo was initialised on 2026-12-26 (branch `main`). `/pr-review` still needs a GitHub remote |
| Model pins | `settings.json` `env` | Pinned to the IDs your gateway currently serves (`claude-*-5-5[1m]`). Newer models (Opus/Sonnet 5.6) exist; update the pins between sessions once the gateway offers them |
| `scripts/claude_usage/prices.json` | — | Official prices per model, so `/cost-report` can show dollars |

## 7. Cache TTL decision (Phase 1b)
- **Supported on this version:** yes. The binary documents `ENABLE_PROMPT_CACHING_1H=1` and a settings TTL for subagent and helper requests (`"5m"`/`"1h"`), with `CLAUDE_CODE_SUBAGENT_PROMPT_CACHE_TTL` taking precedence. The settings key's exact name wasn't recoverable from the binary.
- **Pricing:** the official pricing page was unreachable (blocked by the sandbox allowlist). The gateway reports base prices per MTok of Haiku $0.1/$0.5, Sonnet $2/$10 and Opus $4/$20 (input/output). The cache multipliers (5-minute write, 1-hour write, read) are **unverified**; confirm them on the official pricing page.
- **Decision:** leave the TTL at the default (5 minutes). Every cache write so far has been a 5-minute write, and the cache-read share is already 95% on Opus. Switch to 1 hour only if `/cost-report` shows repeated 5-minute cache re-writes after idle gaps costing more than the extra cost of 1-hour writes.

## 8. Items to verify on 2.1.356 (unverified until tested)

| Item | Status |
|---|---|
| `ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL`, `CLAUDE_CODE_SUBAGENT_MODEL` | Present in the binary; your user settings already use the first three. Unverified as a project-level override |
| `effort` in agent frontmatter | Referenced by the harness ("model, reasoning effort, and tools come from its definition"). Unverified per agent |
| `omitClaudeMd: true` on log-triage | The key string is in the binary's frontmatter key table. Unverified |
| `disallowedTools` on opus-consultant | Present in the binary. Unverified |
| `Agent(opus-consultant)` in `tools` | Unverified syntax |
| Spawn-depth limit | No setting found; the binary only records `spawnDepth` in agent metadata. Not set |
| **Grep/Glob tools** | This build appears to use embedded search (Bash `grep` is ugrep, and Grep/Glob aren't exposed as tools). Read-only agents got `Read, Bash` instead of `Read, Grep, Glob`, with instructions to run read-only commands only. This is a deviation from the spec; if Grep/Glob are available, switch back to them for Explore, planner, opus-consultant and architect |
| Skill `context: fork` + `agent:` | Unverified |
| Hook JSON format, exit code 2 | Same format as your user settings' `PreToolUse` hooks. The hook command uses `$CLAUDE_PROJECT_DIR` so it works from any cwd |
| Unscoped rules (`parallel-work.md`) load every session | Unverified; check in a fresh session with `/memory` |
| Agent identity in usage data | **Available:** `subagents/agent-<id>.meta.json` holds `agentType` and `model`; `/cost-report` uses it |
| `Explore.md` overrides the built-in Explore | Unverified; check that `/agents` lists the project version |

## 9. Other notes
- The project `model: sonnet` overrides your user-level `model: opus` in this folder only. Opus is used only through `planner`, `architect` and `opus-consultant`. `opusplan` was not used, because switching models mid-session rewrites the cache.
- Auto memory and persistent agent memory were left as they are and not enabled for agents; measure before enabling.
- `_TEMPLATE.md` is loaded as an agent named `_template`. Its description says not to delegate to it, and it's limited to Read with 1 turn.
- `*.tfvars` isn't denied, because the LLD keeps environment config in `terraform.tfvars`. Keep secrets out of tfvars (use the secret managers), or add `Read(./**/*.tfvars)` to the deny list.
