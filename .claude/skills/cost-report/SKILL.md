---
name: cost-report
description: Show Claude Code cost for this project for the last 7 days - tokens by model, cache-read share, and cost per agent type. Use when asked about cost, usage, tokens or cache health.
model: haiku
argument-hint: "[days, default 7]"
---
Show Claude Code usage for this project. Days = `$ARGUMENTS` if it is a number, otherwise 7.

1. If `scripts/claude_usage/report.py` exists, run `python3 -I scripts/claude_usage/report.py --days <days>` and show its output. Stop.
2. Otherwise run these two commands (set `D=<days>`):

```bash
P="$HOME/.claude/projects/$(pwd | sed 's#[/.]#-#g')"
find "$P" -name '*.jsonl' -mtime -"$D" -print0 | xargs -0 cat | jq -rs '
  [ .[] | select(.type=="assistant" and .message.usage!=null) ] | unique_by(.message.id)
  | map({m:.message.model, u:.message.usage}) | group_by(.m) | map({model:.[0].m, n:length,
      input:(map(.u.input_tokens//0)|add), cache_read:(map(.u.cache_read_input_tokens//0)|add),
      w5m:(map(.u.cache_creation.ephemeral_5m_input_tokens//0)|add),
      w1h:(map(.u.cache_creation.ephemeral_1h_input_tokens//0)|add),
      output:(map(.u.output_tokens//0)|add)})
  | .[] | (.input+.cache_read+.w5m+.w1h) as $t
  | "\(.model)\tcalls=\(.n)\tin=\(.input)\tcache_read=\(.cache_read)\tcache_write_5m=\(.w5m)\tcache_write_1h=\(.w1h)\tout=\(.output)\tcache_read_share=\(if $t>0 then (.cache_read*1000/$t|floor)/10 else 0 end)%"'
```

```bash
P="$HOME/.claude/projects/$(pwd | sed 's#[/.]#-#g')"
find "$P" -path '*/subagents/*.meta.json' -mtime -"$D" | while read -r m; do
  t=$(jq -r .agentType "$m"); j="${m%.meta.json}.jsonl"
  [ -f "$j" ] && jq -rs --arg t "$t" '[.[] | select(.type=="assistant" and .message.usage!=null)] | unique_by(.message.id) | .[]
    | [$t, .message.model, (.message.usage.input_tokens//0)+(.message.usage.cache_read_input_tokens//0)+(.message.usage.cache_creation_input_tokens//0), .message.usage.output_tokens//0] | @tsv' "$j"
done | awk -F'\t' '{k=$1" ("$2")"; i[k]+=$3; o[k]+=$4; n[k]++} END {for (k in i) printf "%s\tcalls=%d\tinput_total=%d\toutput=%d\n", k, n[k], i[k], o[k]}'
```

3. Report as two short tables: (a) per model, with cache-read share; (b) per agent type. Convert tokens to dollars only if `scripts/claude_usage/prices.json` exists; never guess prices.
4. Warn if any model's cache-read share is below 70%. That usually means CLAUDE.md, rules, agents, settings or MCP servers changed mid-session.
