---
name: pr-review
description: Review a GitHub pull request by number with the code-reviewer agent.
context: fork
agent: code-reviewer
argument-hint: "<PR number>"
---
Review pull request #$ARGUMENTS.

Use `gh pr view $ARGUMENTS` and `gh pr diff $ARGUMENTS` (read-only). Don't comment, approve or push. Return ranked findings only.
