---
name: implement
description: Carry out an approved plan from docs/plans/ with the Sonnet implementer.
context: fork
agent: implementer
argument-hint: "<path to plan, e.g. docs/plans/ingestion.md> [step range]"
---
Implement this approved plan: $ARGUMENTS

Read the plan file first. Do only the steps it lists (or the step range given). Run the checks for the packages you touched. Don't commit.
