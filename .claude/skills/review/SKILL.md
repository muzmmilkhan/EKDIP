---
name: review
description: Review the current diff (staged and unstaged) and return ranked findings.
context: fork
agent: code-reviewer
argument-hint: "[optional: path, commit range or focus area]"
---
Review the current changes in this repo. Scope or focus: $ARGUMENTS

If no scope is given, review `git diff` plus `git diff --cached`. Return ranked findings only.
