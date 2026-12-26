---
name: _template
description: Template for new agents. Do not delegate here. Copy this file, rename it, and write a description that starts with "Delegate here to ..." followed by the trigger.
model: haiku
effort: low
tools: Read
maxTurns: 1
---
<Instructions: what the agent does, which files it may touch, which commands it may run.>

<Tier: haiku for search/summaries, sonnet for code changes/tests/review, opus only for architecture/plans/one narrow question.>

Return at most <N words/lines>: <exact shape of the answer>.
