# Claude Code usage report (placeholder)

A Python standard-library-only script, not written yet. Used by the `/cost-report` skill.

## Inputs (checked on Claude Code 2.1.356)
- Main session transcripts: `~/.claude/projects/<project-slug>/<session-id>.jsonl`. Each assistant message has `message.model` and `message.usage` with `input_tokens`, `output_tokens`, `cache_read_input_tokens`, `cache_creation_input_tokens`, and `cache_creation.ephemeral_5m_input_tokens` / `ephemeral_1h_input_tokens`.
- Subagent transcripts: `~/.claude/projects/<project-slug>/<session-id>/subagents/agent-<id>.jsonl`, plus `agent-<id>.meta.json` with `agentType` and `model`. These give the per-agent breakdown.

## Output (last 7 days by default; `--days N`)
1. Total cost by model (prices come from a `prices.json` you maintain from the official pricing page; never hard-coded).
2. Cache-read share = cache_read / (input + cache_read + cache_creation). Shown per day, so a drop after a config change stands out.
3. Cache writes split into 5-minute and 1-hour writes.
4. Cost and token totals per `agentType` (main session shown as `main`).

## Planned usage
```
python3 -I scripts/claude_usage/report.py --days 7
```
